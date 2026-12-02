#include "desktop_note_window.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <windowsx.h>

#include <algorithm>
#include <cmath>
#include <cstring>

namespace {

constexpr wchar_t kDesktopNoteClassName[] = L"PLANTREE_DESKTOP_NOTE_WINDOW";
constexpr wchar_t kDesktopNoteTitle[] = L"PlanTree 今日便笺";
constexpr UINT_PTR kChildHitTestSubclassId = 0x5054;
constexpr UINT_PTR kHostWatchTimerId = 0x5055;
constexpr UINT kHostWatchIntervalMs = 2000;
constexpr int kMinNoteWidth = 260;
constexpr int kMinNoteHeight = 280;
constexpr int kMaxNoteWidth = 860;
constexpr int kMaxNoteHeight = 960;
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

DesktopNoteWindow::DesktopNoteWindow(HWND host_hwnd) : host_hwnd_(host_hwnd) {
  g_active_note_instance = this;
}

DesktopNoteWindow::~DesktopNoteWindow() {
  Destroy();
  if (g_active_note_instance == this) {
    g_active_note_instance = nullptr;
  }
}

bool DesktopNoteWindow::Start() {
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

  HMONITOR monitor =
      ::MonitorFromPoint(POINT{0, 0}, MONITOR_DEFAULTTOPRIMARY);
  const double scale = GetScaleForMonitor(monitor);
  const int init_w = ScalePx(320, scale);
  const int init_h = ScalePx(440, scale);

  const DWORD style = WS_POPUP | WS_THICKFRAME | WS_CLIPCHILDREN;
  const DWORD ex_style = WS_EX_TOOLWINDOW;
  hwnd_ = ::CreateWindowExW(ex_style, kDesktopNoteClassName, kDesktopNoteTitle,
                            style, 0, 0, init_w, init_h, nullptr, nullptr,
                            instance, this);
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
          first_frame_rendered_ = true;
          FlushPendingSnapshot();
          NotifyHostReady();
          if (!IsVisible()) {
            RevealIfReady();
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
        if (method == "dispatchActionJson") {
          if (call.arguments() != nullptr &&
              std::holds_alternative<std::string>(*call.arguments())) {
            SendActionToHost(std::get<std::string>(*call.arguments()));
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        result->NotImplemented();
      });

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    first_frame_rendered_ = true;
    if (!IsVisible()) {
      RevealIfReady();
    }
  });
  flutter_controller_->ForceRedraw();

  ::SetTimer(hwnd_, kHostWatchTimerId, kHostWatchIntervalMs, nullptr);
  // Immediately announce our HWND to the host process so pending open/snapshot
  // messages can be delivered without waiting for any extra delay.
  NotifyHostReady();
  return true;
}

void DesktopNoteWindow::NotifyHostReady() {
  if (!IsCreated() || host_hwnd_ == nullptr) {
    return;
  }
  SendCopyDataTimeout(host_hwnd_, hwnd_, kCopyDataNoteReady, nullptr, 0, 500);
}

void DesktopNoteWindow::SendActionToHost(const std::string& action_json) {
  if (host_hwnd_ == nullptr || !::IsWindow(host_hwnd_)) {
    return;
  }
  // Grant foreground activation rights to the main panel process before
  // requesting it to come to the front.
  if (action_json.find("openMainPanel") != std::string::npos) {
    DWORD host_pid = 0;
    ::GetWindowThreadProcessId(host_hwnd_, &host_pid);
    if (host_pid != 0) {
      ::AllowSetForegroundWindow(host_pid);
    }
  }
  SendCopyDataString(host_hwnd_, hwnd_, kCopyDataNoteAction, action_json, 500);
}

void DesktopNoteWindow::HandleOpenNote(const DesktopNoteConfig& config) {
  always_on_top_ = config.always_on_top != 0;
  locked_ = config.locked != 0;
  opacity_percent_ = std::clamp<int>(config.opacity_percent, 70, 100);
  activate_on_open_ = config.activate_on_open != 0;
  want_visible_ = true;

  ApplyPlacement(config);
  ApplyOpacity();
  RevealIfReady();
}

void DesktopNoteWindow::RevealIfReady() {
  if (is_destroying_ || !IsCreated() || !want_visible_) {
    return;
  }
  if (!first_frame_rendered_ && !client_ready_) {
    return;
  }
  ::ShowWindow(hwnd_,
               activate_on_open_ ? SW_SHOWNORMAL : SW_SHOWNOACTIVATE);
  ApplyZOrder(/*bring_to_top=*/true);
  if (activate_on_open_) {
    ::BringWindowToTop(hwnd_);
    ::SetForegroundWindow(hwnd_);
    if (child_hwnd_ != nullptr) {
      ::SetFocus(child_hwnd_);
    }
  }
  InstallForegroundHook();
  if (flutter_controller_) {
    flutter_controller_->ForceRedraw();
  }
}

void DesktopNoteWindow::HandleUpdateStyle(const DesktopNoteStyle& style) {
  const bool z_changed = always_on_top_ != (style.always_on_top != 0);
  always_on_top_ = style.always_on_top != 0;
  locked_ = style.locked != 0;
  opacity_percent_ = std::clamp<int>(style.opacity_percent, 70, 100);
  if (!IsCreated()) {
    return;
  }
  ApplyOpacity();
  if (z_changed && IsVisible()) {
    ApplyZOrder(false);
  }
}

void DesktopNoteWindow::HandleResizeNote(const DesktopNoteResizeMsg& msg) {
  if (!IsCreated()) {
    return;
  }
  RECT rect = {};
  if (!::GetWindowRect(hwnd_, &rect)) {
    return;
  }
  HMONITOR monitor = ::MonitorFromWindow(hwnd_, MONITOR_DEFAULTTONEAREST);
  const double scale = GetScaleForMonitor(monitor);
  int new_phys_w = ScalePx(
      std::clamp<int>(msg.width_dp, kMinNoteWidth, kMaxNoteWidth), scale);
  int new_left = rect.left;
  const int cur_h = rect.bottom - rect.top;

  MONITORINFO mi = {};
  mi.cbSize = sizeof(mi);
  if (::GetMonitorInfoW(monitor, &mi)) {
    const RECT& work = mi.rcWork;
    new_phys_w = std::min(new_phys_w, std::max<int>(work.right - work.left, 200));
    if (msg.anchor_nearest_edge != 0) {
      const int note_center = (rect.left + rect.right) / 2;
      const int work_center = (work.left + work.right) / 2;
      if (note_center >= work_center) {
        new_left = rect.right - new_phys_w;
      }
    }
    new_left = std::clamp(new_left, static_cast<int>(work.left),
                          static_cast<int>(work.right - new_phys_w));
  }

  ::SetWindowPos(hwnd_, nullptr, new_left, rect.top, new_phys_w, cur_h,
                 SWP_NOZORDER | SWP_NOACTIVATE);
  NotifyBoundsChanged();
}

void DesktopNoteWindow::HandlePushSnapshot(const std::string& snapshot_json) {
  last_snapshot_json_ = snapshot_json;
  FlushPendingSnapshot();
}

void DesktopNoteWindow::FlushPendingSnapshot() {
  if (!client_ready_ || !client_channel_ || last_snapshot_json_.empty()) {
    return;
  }
  client_channel_->InvokeMethod(
      "onSnapshotJson",
      std::make_unique<flutter::EncodableValue>(last_snapshot_json_));
}

void DesktopNoteWindow::Hide() {
  want_visible_ = false;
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
  want_visible_ = false;
  UninstallForegroundHook();
  client_ready_ = false;
  client_channel_.reset();

  if (hwnd_ != nullptr && ::IsWindow(hwnd_)) {
    ::KillTimer(hwnd_, kHostWatchTimerId);
  }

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

void DesktopNoteWindow::ApplyPlacement(const DesktopNoteConfig& config) {
  if (!IsCreated()) {
    return;
  }
  POINT anchor_pt = {config.x, config.y};
  HMONITOR monitor = config.has_position != 0
                         ? ::MonitorFromPoint(anchor_pt, MONITOR_DEFAULTTONEAREST)
                         : ::MonitorFromPoint(POINT{0, 0}, MONITOR_DEFAULTTOPRIMARY);
  const double scale = GetScaleForMonitor(monitor);
  int phys_w = ScalePx(
      std::clamp<int>(config.width_dp, kMinNoteWidth, kMaxNoteWidth), scale);
  int phys_h = ScalePx(
      std::clamp<int>(config.height_dp, kMinNoteHeight, kMaxNoteHeight), scale);
  int phys_x = config.x;
  int phys_y = config.y;

  MONITORINFO mi = {};
  mi.cbSize = sizeof(mi);
  if (::GetMonitorInfoW(monitor, &mi)) {
    const RECT& work = mi.rcWork;
    phys_w = std::min(phys_w, std::max<int>(work.right - work.left, 200));
    phys_h = std::min(phys_h, std::max<int>(work.bottom - work.top, 200));
    if (config.has_position == 0) {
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
  ::SetWindowPos(hwnd_, nullptr, 0, 0, 0, 0,
                 SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE |
                     SWP_NOZORDER | SWP_NOACTIVATE);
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

void DesktopNoteWindow::ApplyZOrder(bool bring_to_top) {
  if (!IsCreated()) {
    return;
  }
  if (always_on_top_) {
    ::SetWindowPos(hwnd_, HWND_TOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    return;
  }

  if (bring_to_top || IsDesktopShellWindow(::GetForegroundWindow())) {
    // Bounce through HWND_TOPMOST -> HWND_NOTOPMOST so the note reliably rises
    // above all normal windows (including cross-process foreground apps) while
    // yielding cleanly once the user clicks another window.
    ::SetWindowPos(hwnd_, HWND_TOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    ::SetWindowPos(hwnd_, HWND_NOTOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    return;
  }

  ::SetWindowPos(hwnd_, HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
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
  if (!IsCreated() || host_hwnd_ == nullptr) {
    return;
  }
  RECT rect = {};
  if (!::GetWindowRect(hwnd_, &rect)) {
    return;
  }
  HMONITOR monitor = ::MonitorFromWindow(hwnd_, MONITOR_DEFAULTTONEAREST);
  const double scale = GetScaleForMonitor(monitor);

  DesktopNoteBoundsMsg msg;
  msg.x = rect.left;
  msg.y = rect.top;
  msg.width_dp = std::clamp(UnscalePx(rect.right - rect.left, scale),
                            kMinNoteWidth, kMaxNoteWidth);
  msg.height_dp = std::clamp(UnscalePx(rect.bottom - rect.top, scale),
                             kMinNoteHeight, kMaxNoteHeight);
  SendCopyDataTimeout(host_hwnd_, hwnd_, kCopyDataNoteBounds, &msg,
                      sizeof(msg), 500);
}

LRESULT DesktopNoteWindow::HandleCopyData(const COPYDATASTRUCT* cds) {
  if (cds == nullptr || is_destroying_) {
    return FALSE;
  }
  switch (cds->dwData) {
    case kCopyDataOpenNote:
      if (cds->cbData == sizeof(DesktopNoteConfig) && cds->lpData != nullptr) {
        DesktopNoteConfig cfg;
        std::memcpy(&cfg, cds->lpData, sizeof(cfg));
        HandleOpenNote(cfg);
        return TRUE;
      }
      return FALSE;
    case kCopyDataHideNote:
      Hide();
      return TRUE;
    case kCopyDataUpdateStyle:
      if (cds->cbData == sizeof(DesktopNoteStyle) && cds->lpData != nullptr) {
        DesktopNoteStyle style;
        std::memcpy(&style, cds->lpData, sizeof(style));
        HandleUpdateStyle(style);
        return TRUE;
      }
      return FALSE;
    case kCopyDataResizeNote:
      if (cds->cbData == sizeof(DesktopNoteResizeMsg) &&
          cds->lpData != nullptr) {
        DesktopNoteResizeMsg resize_msg;
        std::memcpy(&resize_msg, cds->lpData, sizeof(resize_msg));
        HandleResizeNote(resize_msg);
        return TRUE;
      }
      return FALSE;
    case kCopyDataPushSnapshot:
      if (cds->lpData != nullptr && cds->cbData > 0) {
        std::string json(static_cast<const char*>(cds->lpData), cds->cbData);
        HandlePushSnapshot(json);
      }
      return TRUE;
    case kCopyDataQuitNote:
      Hide();
      ::PostQuitMessage(0);
      return TRUE;
    default:
      return FALSE;
  }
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
  if (message == WM_COPYDATA) {
    return HandleCopyData(reinterpret_cast<const COPYDATASTRUCT*>(lparam));
  }

  if (message == WM_TIMER && wparam == kHostWatchTimerId) {
    if (host_hwnd_ != nullptr && !::IsWindow(host_hwnd_)) {
      ::PostQuitMessage(0);
    }
    return 0;
  }

  if (message == WM_CLOSE) {
    Hide();
    SendActionToHost("{\"action\":\"closeNote\"}");
    return 0;
  }

  if (message == WM_NCCALCSIZE) {
    return 0;
  }

  if (message == WM_NCACTIVATE) {
    if (::IsIconic(hwnd)) {
      return ::DefWindowProcW(hwnd, message, wparam, lparam);
    }
    // Suppress DefWindowProcW's legacy Win32 WS_THICKFRAME border repaint on
    // focus transitions while allowing normal activation to proceed.
    return TRUE;
  }

  if (message == WM_NCPAINT) {
    return 0;
  }

  if (message == WM_NCHITTEST) {
    const LRESULT hit = HandleNcHitTest(hwnd, lparam);
    if (hit != HTCLIENT) {
      return hit;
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
    ::SetWindowPos(self->hwnd_, HWND_TOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    ::SetWindowPos(self->hwnd_, HWND_NOTOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  }
}
