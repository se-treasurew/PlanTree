#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <optional>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {
  ReleaseSingleInstanceMutex();
}

void FlutterWindow::SetSingleInstanceMutex(HANDLE mutex_handle) {
  single_instance_mutex_ = mutex_handle;
}

void FlutterWindow::ReleaseSingleInstanceMutex() {
  if (single_instance_mutex_ != nullptr) {
    ::ReleaseMutex(single_instance_mutex_);
    ::CloseHandle(single_instance_mutex_);
    single_instance_mutex_ = nullptr;
  }
}

void FlutterWindow::BringToFront() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr || !::IsWindow(hwnd)) {
    return;
  }
  if (::IsIconic(hwnd)) {
    ::ShowWindow(hwnd, SW_RESTORE);
  } else {
    ::ShowWindow(hwnd, SW_SHOWNORMAL);
  }

  HWND foreground = ::GetForegroundWindow();
  DWORD fg_tid =
      foreground != nullptr ? ::GetWindowThreadProcessId(foreground, nullptr) : 0;
  DWORD cur_tid = ::GetCurrentThreadId();
  bool attached = false;
  if (fg_tid != 0 && fg_tid != cur_tid) {
    attached = ::AttachThreadInput(cur_tid, fg_tid, TRUE) != 0;
  }
  ::BringWindowToTop(hwnd);
  ::SetForegroundWindow(hwnd);
  ::SetActiveWindow(hwnd);
  if (attached) {
    ::AttachThreadInput(cur_tid, fg_tid, FALSE);
  }

  if (flutter_controller_) {
    flutter_controller_->ForceRedraw();
  }
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  activate_window_message_ =
      ::RegisterWindowMessageW(kPlanTreeActivateMessageName);
  if (GetHandle() != nullptr) {
    ::SetPropW(GetHandle(), kPlanTreeWindowPropName,
               reinterpret_cast<HANDLE>(1));
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  window_host_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.plantree.app/window_host",
          &flutter::StandardMethodCodec::GetInstance());
  window_host_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const std::string& method = call.method_name();
        if (method == "getWindowHandle") {
          const auto handle =
              static_cast<int64_t>(reinterpret_cast<intptr_t>(GetHandle()));
          result->Success(flutter::EncodableValue(handle));
          return;
        }
        if (method == "setHideOnClose") {
          if (call.arguments() != nullptr &&
              std::holds_alternative<bool>(*call.arguments())) {
            hide_on_close_ = std::get<bool>(*call.arguments());
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "showAndFocus") {
          BringToFront();
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "hideToTray") {
          if (GetHandle() != nullptr) {
            ::ShowWindow(GetHandle(), SW_HIDE);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "quitApplication") {
          is_quitting_ = true;
          hide_on_close_ = false;
          HWND hwnd = GetHandle();
          if (hwnd != nullptr) {
            ::RemovePropW(hwnd, kPlanTreeWindowPropName);
          }
          ReleaseSingleInstanceMutex();
          result->Success(flutter::EncodableValue(true));
          if (hwnd != nullptr && ::IsWindow(hwnd)) {
            ::PostMessageW(hwnd, WM_CLOSE, 0, 0);
          } else {
            ::PostQuitMessage(0);
          }
          return;
        }
        result->NotImplemented();
      });

  // Zero-flash startup: do not auto-show the native window on the first frame.
  // Visibility is explicitly controlled by Dart's WindowsDesktopLifecycleService
  // so `--minimized` launches stay completely hidden in the system tray.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  is_quitting_ = true;
  window_host_channel_.reset();
  if (GetHandle() != nullptr) {
    ::RemovePropW(GetHandle(), kPlanTreeWindowPropName);
  }
  ReleaseSingleInstanceMutex();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (activate_window_message_ != 0 && message == activate_window_message_) {
    if (!is_quitting_) {
      BringToFront();
    }
    return 0;
  }

  // Handle WM_CLOSE natively before plugins so close-to-tray and explicit exit
  // are deterministic and never fight third-party WndProc subclasses.
  if (message == WM_CLOSE) {
    if (hide_on_close_ && !is_quitting_) {
      ::ShowWindow(hwnd, SW_HIDE);
      return 0;
    }
    is_quitting_ = true;
    if (hwnd != nullptr) {
      ::RemovePropW(hwnd, kPlanTreeWindowPropName);
    }
    ReleaseSingleInstanceMutex();
    ::DestroyWindow(hwnd);
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_POWERBROADCAST:
      if (wparam == PBT_APMRESUMEAUTOMATIC ||
          wparam == PBT_APMRESUMESUSPEND) {
        if (window_host_channel_) {
          window_host_channel_->InvokeMethod("onSystemResume", nullptr);
        }
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
