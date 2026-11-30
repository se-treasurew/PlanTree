#include "desktop_note_window.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <windowsx.h>

#include <algorithm>
#include <cmath>
#include <string>

namespace {

constexpr wchar_t kDesktopNoteClassName[] = L"PLANTREE_DESKTOP_NOTE_WINDOW";
constexpr wchar_t kDesktopNoteTitle[] = L"PlanTree 今日便笺";
constexpr UINT_PTR kChildHitTestSubclassId = 0x5054;
constexpr int kMinNoteWidth = 260;
constexpr int kMinNoteHeight = 280;
constexpr int kMaxNoteWidth = 560;
constexpr int kMaxNoteHeight = 900;
constexpr int kResizeEdgeLogicalPx = 6;
constexpr int kDefaultEdgeMarginLogicalPx = 24;

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif
#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif
#ifndef DWMWCP_ROUND
#define DWMWCP_ROUND 2
#endif

DesktopNoteWindow* g_active_note_instance = nullptr;
HBRUSH g_note_bg_brush = nullptr;
bool g_note_class_registered = false;

int ScalePx(int logical, double scale) {
  return static_cast<int>(std::lround(logical * scale));
}

int UnscalePx(int physical, double scale) {
  if (scale <= 0.0) {
    return physical;
  }
  return static_cast<int>(std::lround(physical / scale));
}

double GetScaleForMonitor(HMONITOR monitor) {
  const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  return dpi > 0 ? (dpi / 96.0) : 1.0;
}

bool IsDesktopShellWindow(HWND hwnd) {
  if (hwnd == nullptr) {
    return false;
  }
  wchar_t class_name[64] = {};
  if (::GetClassNameW(hwnd, class_name, 64) <= 0) {
    return false;
  }
  return ::wcscmp(class_name, L"WorkerW") == 0 ||
         ::wcscmp(class_name, L"Progman") == 0;
}

}  // namespace

DesktopNoteWindow::DesktopNoteWindow(ClientActionCallback on_client_action,
                                     BoundsChangedCallback on_bounds_changed,
                                     ClientReadyCallback on_client_ready)
    : on_client_action_(std::move(on_client_action)),
      on_bounds_changed_(std::move(on_bounds_changed)),
      on_client_ready_(std::move(on_client_ready)) {
  g_active_note_instance = this;
}

DesktopNoteWindow::~DesktopNoteWindow() {
  Destroy();
  if (g_active_note_instance == this) {
    g_active_note_instance = nullptr;
  }
}

bool DesktopNoteWindow::OpenOrShow(
    const DesktopNoteConfig& config,
    const flutter::EncodableValue* initial_snapshot) {
  always_on_top_ = config.always_on_top;
  locked_ = config.locked;
  opacity_percent_ = std::clamp(config.opacity_percent, 70, 100);
  if (initial_snapshot != nullptr) {
    last_snapshot_ = std::make_unique<flutter::EncodableValue>(*initial_snapshot);
  }

  if (!IsCreated()) {
    if (!Create(config)) {
      return false;
    }
  } else {
    ApplyPlacement(config);
    ApplyOpacity();
    ApplyZOrder(true);
    ::ShowWindow(hwnd_, SW_SHOWNOACTIVATE);
    if (flutter_controller_) {
      flutter_controller_->ForceRedraw();
    }
    FlushPendingSnapshot();
  }

  InstallForegroundHook();
  return true;
}

void DesktopNoteWindow::Hide() {
  UninstallForegroundHook();
  if (IsCreated()) {
    ::ShowWindow(hwnd_, SW_HIDE);
  }
}

void DesktopNoteWindow::Destroy() {
  if (is_destroying_) {
    return;
  }
  is_destroying_ = true;
  UninstallForegroundHook();
  client_ready_ = false;
  client_channel_.reset();

  if (child_hwnd_ != nullptr && ::IsWindow(child_hwnd_)) {
    ::RemoveWindowSubclass(child_hwnd_, ChildSubclassProc,
                           kChildHitTestSubclassId);
    child_hwnd_ = nullptr;
  }

  if (flutter_controller_) {
    flutter_controller_.reset();
  }

  if (hwnd_ != nullptr) {
    HWND target = hwnd_;
    hwnd_ = nullptr;
    if (::IsWindow(target)) {
      ::DestroyWindow(target);
    }
  }

  is_destroying_ = false;
}

void DesktopNoteWindow::UpdateWindowStyle(bool always_on_top,
                                          bool locked,
                                          int opacity_percent) {
  const bool z_changed = always_on_top_ != always_on_top;
  always_on_top_ = always_on_top;
  locked_ = locked;
  opacity_percent_ = std::clamp(opacity_percent, 70, 100);
  if (!IsCreated()) {
    return;
  }
  ApplyOpacity();
  if (z_changed) {
    ApplyZOrder(false);
  }
}

void DesktopNoteWindow::PushSnapshot(const flutter::EncodableValue& snapshot) {
  last_snapshot_ = std::make_unique<flutter::EncodableValue>(snapshot);
  FlushPendingSnapshot();
}

void DesktopNoteWindow::FlushPendingSnapshot() {
  if (!client_ready_ || !client_channel_ || !last_snapshot_) {
    return;
  }
  client_channel_->InvokeMethod(
      "onSnapshotUpdated",
      std::make_unique<flutter::EncodableValue>(*last_snapshot_));
}

bool DesktopNoteWindow::Create(const DesktopNoteConfig& config) {
  HINSTANCE instance = ::GetModuleHandleW(nullptr);
  if (!g_note_class_registered) {
    g_note_bg_brush = ::CreateSolidBrush(RGB(0xF9, 0xFA, 0xFB));
    WNDCLASSW wc = {};
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = DesktopNoteWindow::WndProc;
    wc.hInstance = instance;
    wc.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
    wc.hbrBackground = g_note_bg_brush;
    wc.lpszClassName = kDesktopNoteClassName;
    ::RegisterClassW(&wc);
    g_note_class_registered = true;
  }

  POINT anchor_pt = {config.x, config.y};
  HMONITOR monitor = config.has_position
                         ? ::MonitorFromPoint(anchor_pt, MONITOR_DEFAULTTONEAREST)
                         : ::MonitorFromPoint(POINT{0, 0}, MONITOR_DEFAULTTOPRIMARY);
  const double scale = GetScaleForMonitor(monitor);

  const int clamped_w =
      std::clamp(config.width_dp, kMinNoteWidth, kMaxNoteWidth);
  const int clamped_h =
      std::clamp(config.height_dp, kMinNoteHeight, kMaxNoteHeight);
  int phys_w = ScalePx(clamped_w, scale);
  int phys_h = ScalePx(clamped_h, scale);
  int phys_x = config.x;
  int phys_y = config.y;

  MONITORINFO mi = {};
  mi.cbSize = sizeof(mi);
  if (::GetMonitorInfoW(monitor, &mi)) {
    const RECT& work = mi.rcWork;
    const int work_w = work.right - work.left;
    const int work_h = work.bottom - work.top;
    phys_w = std::min(phys_w, std::max(work_w, 200));
    phys_h = std::min(phys_h, std::max(work_h, 200));
    if (!config.has_position) {
      const int margin = ScalePx(kDefaultEdgeMarginLogicalPx, scale);
      phys_x = work.right - phys_w - margin;
      phys_y = work.top + margin;
    } else {
      phys_x = std::clamp(phys_x, static_cast<int>(work.left),
                          static_cast<int>(work.right - phys_w));
      phys_y = std::clamp(phys_y, static_cast<int>(work.top),
                          static_cast<int>(work.bottom - phys_h));
    }
  }

  has_shown_initially_ = false;
  client_ready_ = false;

  const DWORD style = WS_POPUP | WS_THICKFRAME | WS_CLIPCHILDREN;
  const DWORD ex_style = WS_EX_TOOLWINDOW;
  hwnd_ = ::CreateWindowExW(ex_style, kDesktopNoteClassName, kDesktopNoteTitle,
                            style, phys_x, phys_y, phys_w, phys_h, nullptr,
                            nullptr, instance, this);
  if (hwnd_ == nullptr) {
    return false;
  }

  ApplyDwmStyling();
  ApplyOpacity();

  RECT client = {};
  ::GetClientRect(hwnd_, &client);

  flutter::DartProject note_project(L"data");
  note_project.set_dart_entrypoint("desktopNoteMain");

  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      client.right - client.left, client.bottom - client.top, note_project);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    Destroy();
    return false;
  }

  // Intentionally do NOT call RegisterPlugins() here: the desktop note engine
  // communicates exclusively via com.plantree.app/desktop_note_client so
  // global plugin channels (e.g. local_notifier) remain bound to main engine.
  child_hwnd_ = flutter_controller_->view()->GetNativeWindow();
  ::SetParent(child_hwnd_, hwnd_);
  ::MoveWindow(child_hwnd_, client.left, client.top,
               client.right - client.left, client.bottom - client.top, TRUE);
  ::SetWindowSubclass(child_hwnd_, ChildSubclassProc, kChildHitTestSubclassId,
                      reinterpret_cast<DWORD_PTR>(this));

  client_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.plantree.app/desktop_note_client",
          &flutter::StandardMethodCodec::GetInstance());
  client_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const std::string& method = call.method_name();
        if (method == "ready") {
          client_ready_ = true;
          FlushPendingSnapshot();
          if (on_client_ready_) {
            on_client_ready_();
          }
          if (!is_destroying_ && IsCreated() && !has_shown_initially_) {
            has_shown_initially_ = true;
            ::ShowWindow(hwnd_, SW_SHOWNOACTIVATE);
            ApplyZOrder(true);
            if (flutter_controller_) {
              flutter_controller_->ForceRedraw();
            }
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "startDrag") {
          if (!locked_ && IsCreated()) {
            ::ReleaseCapture();
            ::SendMessageW(hwnd_, WM_NCLBUTTONDOWN, HTCAPTION, 0);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "dispatchAction") {
          if (call.arguments() != nullptr &&
              std::holds_alternative<flutter::EncodableMap>(
                  *call.arguments())) {
            const auto& map =
                std::get<flutter::EncodableMap>(*call.arguments());
            if (on_client_action_) {
              on_client_action_(map);
            }
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        result->NotImplemented();
      });

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    if (!is_destroying_ && IsCreated() && !has_shown_initially_) {
      has_shown_initially_ = true;
      ::ShowWindow(hwnd_, SW_SHOWNOACTIVATE);
      ApplyZOrder(true);
    }
  });
  flutter_controller_->ForceRedraw();

  return true;
}

void DesktopNoteWindow::ApplyPlacement(const DesktopNoteConfig& config) {
  if (!IsCreated()) {
    return;
  }
  POINT anchor_pt = {config.x, config.y};
  HMONITOR monitor = config.has_position
                         ? ::MonitorFromPoint(anchor_pt, MONITOR_DEFAULTTONEAREST)
                         : ::MonitorFromWindow(hwnd_, MONITOR_DEFAULTTOPRIMARY);
  const double scale = GetScaleForMonitor(monitor);
  int phys_w = ScalePx(
      std::clamp(config.width_dp, kMinNoteWidth, kMaxNoteWidth), scale);
  int phys_h = ScalePx(
      std::clamp(config.height_dp, kMinNoteHeight, kMaxNoteHeight), scale);
  int phys_x = config.x;
  int phys_y = config.y;

  MONITORINFO mi = {};
  mi.cbSize = sizeof(mi);
  if (::GetMonitorInfoW(monitor, &mi)) {
    const RECT& work = mi.rcWork;
    phys_w = std::min(phys_w, std::max<int>(work.right - work.left, 200));
    phys_h = std::min(phys_h, std::max<int>(work.bottom - work.top, 200));
    if (!config.has_position) {
      const int margin = ScalePx(kDefaultEdgeMarginLogicalPx, scale);
      phys_x = work.right - phys_w - margin;
      phys_y = work.top + margin;
    } else {
      phys_x = std::clamp(phys_x, static_cast<int>(work.left),
                          static_cast<int>(work.right - phys_w));
      phys_y = std::clamp(phys_y, static_cast<int>(work.top),
                          static_cast<int>(work.bottom - phys_h));
    }
  }

  ::SetWindowPos(hwnd_, nullptr, phys_x, phys_y, phys_w, phys_h,
                 SWP_NOZORDER | SWP_NOACTIVATE);
}

void DesktopNoteWindow::ApplyDwmStyling() {
  if (!IsCreated()) {
    return;
  }
  BOOL dark_mode = FALSE;
  ::DwmSetWindowAttribute(hwnd_, DWMWA_USE_IMMERSIVE_DARK_MODE, &dark_mode,
                          sizeof(dark_mode));
  DWORD corner_pref = DWMWCP_ROUND;
  ::DwmSetWindowAttribute(hwnd_, DWMWA_WINDOW_CORNER_PREFERENCE, &corner_pref,
                          sizeof(corner_pref));
  const MARGINS shadow_margins = {0, 0, 0, 1};
  ::DwmExtendFrameIntoClientArea(hwnd_, &shadow_margins);
}

void DesktopNoteWindow::ApplyOpacity() {
  if (!IsCreated()) {
    return;
  }
  const LONG_PTR ex_style = ::GetWindowLongPtrW(hwnd_, GWL_EXSTYLE);
  if (opacity_percent_ < 100) {
    if ((ex_style & WS_EX_LAYERED) == 0) {
      ::SetWindowLongPtrW(hwnd_, GWL_EXSTYLE, ex_style | WS_EX_LAYERED);
    }
    const BYTE alpha = static_cast<BYTE>(
        std::clamp(std::lround(opacity_percent_ * 255.0 / 100.0), 178L, 255L));
    ::SetLayeredWindowAttributes(hwnd_, 0, alpha, LWA_ALPHA);
  } else if ((ex_style & WS_EX_LAYERED) != 0) {
    ::SetWindowLongPtrW(hwnd_, GWL_EXSTYLE, ex_style & ~WS_EX_LAYERED);
  }
}

void DesktopNoteWindow::ApplyZOrder(bool lift_above_desktop_if_needed) {
  if (!IsCreated()) {
    return;
  }
  if (always_on_top_) {
    ::SetWindowPos(hwnd_, HWND_TOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    return;
  }

  if (lift_above_desktop_if_needed &&
      IsDesktopShellWindow(::GetForegroundWindow())) {
    allow_zorder_lift_ = true;
    ::SetWindowPos(hwnd_, HWND_TOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    ::SetWindowPos(hwnd_, HWND_NOTOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    allow_zorder_lift_ = false;
    return;
  }

  allow_zorder_lift_ = true;
  ::SetWindowPos(hwnd_, HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  ::SetWindowPos(hwnd_, HWND_BOTTOM, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  allow_zorder_lift_ = false;
}

void DesktopNoteWindow::InstallForegroundHook() {
  if (foreground_hook_ != nullptr) {
    return;
  }
  foreground_hook_ = ::SetWinEventHook(
      EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, nullptr,
      DesktopNoteWindow::ForegroundWinEventProc, 0, 0, WINEVENT_OUTOFCONTEXT);
}

void DesktopNoteWindow::UninstallForegroundHook() {
  if (foreground_hook_ != nullptr) {
    ::UnhookWinEvent(foreground_hook_);
    foreground_hook_ = nullptr;
  }
}

void DesktopNoteWindow::NotifyBoundsChanged() {
  if (!IsCreated() || !on_bounds_changed_) {
    return;
  }
  RECT rect = {};
  if (!::GetWindowRect(hwnd_, &rect)) {
    return;
  }
  HMONITOR monitor = ::MonitorFromWindow(hwnd_, MONITOR_DEFAULTTONEAREST);
  const double scale = GetScaleForMonitor(monitor);

  const int width_dp = std::clamp(UnscalePx(rect.right - rect.left, scale),
                                  kMinNoteWidth, kMaxNoteWidth);
  const int height_dp = std::clamp(UnscalePx(rect.bottom - rect.top, scale),
                                   kMinNoteHeight, kMaxNoteHeight);
  on_bounds_changed_(rect.left, rect.top, width_dp, height_dp);
}

LRESULT DesktopNoteWindow::HandleNcHitTest(HWND hwnd,
                                           LPARAM lparam) const noexcept {
  if (locked_) {
    return HTCLIENT;
  }
  RECT rect = {};
  if (!::GetWindowRect(hwnd, &rect)) {
    return HTCLIENT;
  }
  HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  const int edge = ScalePx(kResizeEdgeLogicalPx, GetScaleForMonitor(monitor));
  const int x = GET_X_LPARAM(lparam);
  const int y = GET_Y_LPARAM(lparam);

  const bool left = x >= rect.left && x < rect.left + edge;
  const bool right = x <= rect.right && x > rect.right - edge;
  const bool top = y >= rect.top && y < rect.top + edge;
  const bool bottom = y <= rect.bottom && y > rect.bottom - edge;

  if (top && left) return HTTOPLEFT;
  if (top && right) return HTTOPRIGHT;
  if (bottom && left) return HTBOTTOMLEFT;
  if (bottom && right) return HTBOTTOMRIGHT;
  if (left) return HTLEFT;
  if (right) return HTRIGHT;
  if (top) return HTTOP;
  if (bottom) return HTBOTTOM;
  return HTCLIENT;
}

LRESULT DesktopNoteWindow::HandleMessage(HWND hwnd,
                                         UINT message,
                                         WPARAM wparam,
                                         LPARAM lparam) noexcept {
  if (message == WM_CLOSE) {
    Hide();
    if (on_client_action_) {
      flutter::EncodableMap payload;
      payload[flutter::EncodableValue("action")] =
          flutter::EncodableValue("closeNote");
      on_client_action_(payload);
    }
    return 0;
  }

  if (message == WM_NCCALCSIZE && wparam == TRUE) {
    return 0;
  }

  if (message == WM_NCHITTEST) {
    const LRESULT hit = HandleNcHitTest(hwnd, lparam);
    if (hit != HTCLIENT) {
      return hit;
    }
  }

  if (message == WM_WINDOWPOSCHANGING && !always_on_top_ &&
      !allow_zorder_lift_) {
    auto* wp = reinterpret_cast<WINDOWPOS*>(lparam);
    if (wp != nullptr && (wp->flags & SWP_HIDEWINDOW) == 0) {
      wp->hwndInsertAfter = HWND_BOTTOM;
      wp->flags &= ~SWP_NOZORDER;
    }
  }

  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_GETMINMAXINFO: {
      auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
      if (mmi != nullptr && hwnd != nullptr) {
        HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
        const double scale = GetScaleForMonitor(monitor);
        mmi->ptMinTrackSize.x = ScalePx(kMinNoteWidth, scale);
        mmi->ptMinTrackSize.y = ScalePx(kMinNoteHeight, scale);
        mmi->ptMaxTrackSize.x = ScalePx(kMaxNoteWidth, scale);
        mmi->ptMaxTrackSize.y = ScalePx(kMaxNoteHeight, scale);
        return 0;
      }
      break;
    }
    case WM_SIZE: {
      if (child_hwnd_ != nullptr) {
        RECT rect = {};
        ::GetClientRect(hwnd, &rect);
        ::MoveWindow(child_hwnd_, rect.left, rect.top, rect.right - rect.left,
                     rect.bottom - rect.top, TRUE);
      }
      return 0;
    }
    case WM_DPICHANGED: {
      auto* suggested = reinterpret_cast<RECT*>(lparam);
      if (suggested != nullptr) {
        ::SetWindowPos(hwnd, nullptr, suggested->left, suggested->top,
                       suggested->right - suggested->left,
                       suggested->bottom - suggested->top,
                       SWP_NOZORDER | SWP_NOACTIVATE);
      }
      return 0;
    }
    case WM_EXITSIZEMOVE:
      NotifyBoundsChanged();
      return 0;
    case WM_ACTIVATE:
      if (LOWORD(wparam) != WA_INACTIVE && child_hwnd_ != nullptr) {
        ::SetFocus(child_hwnd_);
      }
      return 0;
    case WM_FONTCHANGE:
      if (flutter_controller_ && flutter_controller_->engine()) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
    case WM_DESTROY:
      hwnd_ = nullptr;
      return 0;
  }

  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

// static
LRESULT CALLBACK DesktopNoteWindow::WndProc(HWND hwnd,
                                            UINT message,
                                            WPARAM wparam,
                                            LPARAM lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    auto* self = static_cast<DesktopNoteWindow*>(cs->lpCreateParams);
    ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    self->hwnd_ = hwnd;
    return ::DefWindowProcW(hwnd, message, wparam, lparam);
  }
  auto* self = reinterpret_cast<DesktopNoteWindow*>(
      ::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (self != nullptr) {
    return self->HandleMessage(hwnd, message, wparam, lparam);
  }
  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

// static
LRESULT CALLBACK DesktopNoteWindow::ChildSubclassProc(
    HWND hwnd,
    UINT message,
    WPARAM wparam,
    LPARAM lparam,
    UINT_PTR subclass_id,
    DWORD_PTR ref_data) noexcept {
  if (message == WM_NCHITTEST) {
    auto* self = reinterpret_cast<DesktopNoteWindow*>(ref_data);
    if (self != nullptr && self->IsCreated() && !self->locked_) {
      if (self->HandleNcHitTest(self->hwnd_, lparam) != HTCLIENT) {
        return HTTRANSPARENT;
      }
    }
  } else if (message == WM_NCDESTROY) {
    ::RemoveWindowSubclass(hwnd, ChildSubclassProc, subclass_id);
  }
  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

// static
void CALLBACK DesktopNoteWindow::ForegroundWinEventProc(
    HWINEVENTHOOK /*hook*/,
    DWORD /*event*/,
    HWND hwnd,
    LONG /*id_object*/,
    LONG /*id_child*/,
    DWORD /*event_thread*/,
    DWORD /*event_time*/) noexcept {
  DesktopNoteWindow* self = g_active_note_instance;
  if (self == nullptr || self->is_destroying_ || !self->IsVisible() ||
      self->always_on_top_) {
    return;
  }
  if (IsDesktopShellWindow(hwnd)) {
    self->allow_zorder_lift_ = true;
    ::SetWindowPos(self->hwnd_, HWND_TOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    ::SetWindowPos(self->hwnd_, HWND_NOTOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    self->allow_zorder_lift_ = false;
  }
}
