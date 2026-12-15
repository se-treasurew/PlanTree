#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>

#include <cstdint>
#include <cstring>
#include <optional>
#include <utility>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {
constexpr int kMinWindowWidth = 900;
constexpr int kMinWindowHeight = 620;
constexpr UINT kMsgFlushPendingNoteState = WM_APP + 0x54;

int ReadMapInt(const flutter::EncodableMap& map,
               const char* key,
               int fallback) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (std::holds_alternative<int32_t>(it->second)) {
    return std::get<int32_t>(it->second);
  }
  if (std::holds_alternative<int64_t>(it->second)) {
    return static_cast<int>(std::get<int64_t>(it->second));
  }
  if (std::holds_alternative<double>(it->second)) {
    return static_cast<int>(std::get<double>(it->second));
  }
  return fallback;
}

bool ReadMapBool(const flutter::EncodableMap& map,
                 const char* key,
                 bool fallback) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (std::holds_alternative<bool>(it->second)) {
    return std::get<bool>(it->second);
  }
  return fallback;
}

std::string ReadMapString(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return {};
  if (std::holds_alternative<std::string>(it->second)) {
    return std::get<std::string>(it->second);
  }
  return {};
}

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return {};
  const int needed = ::MultiByteToWideChar(
      CP_UTF8, MB_ERR_INVALID_CHARS, utf8.data(),
      static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) return {};
  std::wstring out(static_cast<size_t>(needed), L'\0');
  if (::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8.data(),
                            static_cast<int>(utf8.size()), out.data(),
                            needed) <= 0) {
    return {};
  }
  return out;
}

bool IsSafeScriptFileName(const std::wstring& name) {
  if (name.empty() || name.size() > 128) return false;
  if (name.find(L"..") != std::wstring::npos) return false;
  for (wchar_t ch : name) {
    const bool ok = (ch >= L'a' && ch <= L'z') ||
                    (ch >= L'A' && ch <= L'Z') ||
                    (ch >= L'0' && ch <= L'9') ||
                    ch == L'.' || ch == L'_' || ch == L'-';
    if (!ok) return false;
  }
  return name.size() > 4 &&
         name.compare(name.size() - 4, 4, L".ps1") == 0;
}

std::wstring ResolveWindowsPowerShellPath() {
  std::wstring sys_dir(MAX_PATH, L'\0');
  UINT len = ::GetSystemDirectoryW(sys_dir.data(),
                                   static_cast<UINT>(sys_dir.size()));
  if (len > sys_dir.size()) {
    sys_dir.resize(len);
    len = ::GetSystemDirectoryW(sys_dir.data(),
                                static_cast<UINT>(sys_dir.size()));
  }
  if (len == 0 || len > sys_dir.size()) return {};
  sys_dir.resize(len);
  std::wstring candidate =
      sys_dir + L"\\WindowsPowerShell\\v1.0\\powershell.exe";
  const DWORD attrs = ::GetFileAttributesW(candidate.c_str());
  if (attrs != INVALID_FILE_ATTRIBUTES &&
      (attrs & FILE_ATTRIBUTE_DIRECTORY) == 0) {
    return candidate;
  }
  return {};
}

bool LaunchHiddenPowerShellScript(const std::wstring& working_dir,
                                  const std::wstring& script_name) {
  if (working_dir.empty() || !IsSafeScriptFileName(script_name)) {
    return false;
  }
  const DWORD dir_attrs = ::GetFileAttributesW(working_dir.c_str());
  if (dir_attrs == INVALID_FILE_ATTRIBUTES ||
      (dir_attrs & FILE_ATTRIBUTE_DIRECTORY) == 0) {
    return false;
  }
  std::wstring full_script = working_dir;
  if (full_script.back() != L'\\' && full_script.back() != L'/') {
    full_script.push_back(L'\\');
  }
  full_script += script_name;
  const DWORD script_attrs = ::GetFileAttributesW(full_script.c_str());
  if (script_attrs == INVALID_FILE_ATTRIBUTES ||
      (script_attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    return false;
  }

  const std::wstring ps_path = ResolveWindowsPowerShellPath();
  const std::wstring ps_exe = ps_path.empty() ? L"powershell.exe" : ps_path;
  std::wstring cmd_line =
      L"\"" + ps_exe +
      L"\" -NoProfile -NonInteractive -WindowStyle Hidden "
      L"-ExecutionPolicy Bypass -File \"" +
      script_name + L"\"";
  std::vector<wchar_t> cmd_buf(cmd_line.begin(), cmd_line.end());
  cmd_buf.push_back(L'\0');

  STARTUPINFOW si = {};
  si.cb = sizeof(si);
  si.dwFlags = STARTF_USESHOWWINDOW;
  si.wShowWindow = SW_HIDE;
  PROCESS_INFORMATION pi = {};
  const BOOL created = ::CreateProcessW(
      ps_path.empty() ? nullptr : ps_path.c_str(), cmd_buf.data(), nullptr,
      nullptr, FALSE, CREATE_NO_WINDOW, nullptr, working_dir.c_str(), &si, &pi);
  if (!created) {
    return false;
  }
  ::CloseHandle(pi.hThread);
  ::CloseHandle(pi.hProcess);
  return true;
}
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             bool start_minimized,
                             std::wstring window_marker,
                             UINT activate_window_message)
    : project_(project),
      window_marker_(std::move(window_marker)),
      activate_window_message_(activate_window_message),
      start_minimized_(start_minimized) {}

FlutterWindow::~FlutterWindow() {
  TerminateDesktopNoteChild();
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
  has_shown_initially_ = true;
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

bool FlutterWindow::EnsureDesktopNoteProcess() {
  if (is_quitting_ || GetHandle() == nullptr) {
    return false;
  }

  if (note_process_handle_ != nullptr) {
    if (::WaitForSingleObject(note_process_handle_, 0) == WAIT_TIMEOUT) {
      return true;
    }
    ::CloseHandle(note_process_handle_);
    note_process_handle_ = nullptr;
    note_hwnd_ = nullptr;
    note_open_delivered_ = false;
  }

  if (note_job_handle_ == nullptr) {
    note_job_handle_ = ::CreateJobObjectW(nullptr, nullptr);
    if (note_job_handle_ != nullptr) {
      JOBOBJECT_EXTENDED_LIMIT_INFORMATION jeli = {};
      jeli.BasicLimitInformation.LimitFlags =
          JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
      ::SetInformationJobObject(note_job_handle_,
                                JobObjectExtendedLimitInformation, &jeli,
                                sizeof(jeli));
    }
  }

  std::wstring exe_path(MAX_PATH, L'\0');
  DWORD len = ::GetModuleFileNameW(nullptr, exe_path.data(),
                                   static_cast<DWORD>(exe_path.size()));
  while (len == exe_path.size() && exe_path.size() < 32768) {
    exe_path.resize(exe_path.size() * 2);
    len = ::GetModuleFileNameW(nullptr, exe_path.data(),
                               static_cast<DWORD>(exe_path.size()));
  }
  if (len == 0) {
    return false;
  }
  exe_path.resize(len);

  std::wstring exe_dir;
  const size_t slash = exe_path.find_last_of(L"\\/");
  if (slash != std::wstring::npos) {
    exe_dir = exe_path.substr(0, slash);
  }

  const int64_t host_hwnd_val =
      static_cast<int64_t>(reinterpret_cast<intptr_t>(GetHandle()));
  std::wstring cmd_line = L"\"" + exe_path +
                          L"\" --desktop-note --host-hwnd=" +
                          std::to_wstring(host_hwnd_val);
  std::vector<wchar_t> cmd_buf(cmd_line.begin(), cmd_line.end());
  cmd_buf.push_back(L'\0');

  STARTUPINFOW si = {};
  si.cb = sizeof(si);
  PROCESS_INFORMATION pi = {};
  const BOOL created = ::CreateProcessW(
      exe_path.c_str(), cmd_buf.data(), nullptr, nullptr, FALSE,
      CREATE_SUSPENDED, nullptr, exe_dir.empty() ? nullptr : exe_dir.c_str(),
      &si, &pi);
  if (!created) {
    return false;
  }

  if (note_job_handle_ != nullptr) {
    ::AssignProcessToJobObject(note_job_handle_, pi.hProcess);
  }
  ::ResumeThread(pi.hThread);
  ::CloseHandle(pi.hThread);

  note_process_handle_ = pi.hProcess;
  note_hwnd_ = nullptr;
  note_open_delivered_ = false;
  return true;
}

void FlutterWindow::SendPendingNoteState() {
  if (is_quitting_ || note_hwnd_ == nullptr || !::IsWindow(note_hwnd_)) {
    return;
  }
  if (!pending_note_snapshot_json_.empty()) {
    SendCopyDataString(note_hwnd_, GetHandle(), kCopyDataPushSnapshot,
                       pending_note_snapshot_json_, 500);
  }
  if (note_open_pending_ && !note_open_delivered_) {
    if (pending_note_config_.activate_on_open != 0) {
      DWORD note_pid = 0;
      ::GetWindowThreadProcessId(note_hwnd_, &note_pid);
      if (note_pid != 0) {
        ::AllowSetForegroundWindow(note_pid);
      }
    }
    if (SendCopyDataTimeout(note_hwnd_, GetHandle(), kCopyDataOpenNote,
                            &pending_note_config_, sizeof(pending_note_config_),
                            500)) {
      note_open_delivered_ = true;
    }
  }
}

void FlutterWindow::HideDesktopNoteChild() {
  if (note_hwnd_ != nullptr && ::IsWindow(note_hwnd_)) {
    SendCopyDataTimeout(note_hwnd_, GetHandle(), kCopyDataHideNote, nullptr, 0,
                        150);
  }
}

void FlutterWindow::TerminateDesktopNoteChild() {
  note_open_pending_ = false;
  note_open_delivered_ = false;
  if (note_hwnd_ != nullptr && ::IsWindow(note_hwnd_)) {
    SendCopyDataTimeout(note_hwnd_, GetHandle(), kCopyDataQuitNote, nullptr, 0,
                        100);
  }
  note_hwnd_ = nullptr;

  if (note_process_handle_ != nullptr) {
    // Allow brief graceful shutdown for WinEvent/D3D release, then let Job
    // Object close guarantee zero orphan child processes.
    ::WaitForSingleObject(note_process_handle_, 80);
  }
  if (note_job_handle_ != nullptr) {
    ::CloseHandle(note_job_handle_);
    note_job_handle_ = nullptr;
  }
  if (note_process_handle_ != nullptr) {
    ::CloseHandle(note_process_handle_);
    note_process_handle_ = nullptr;
  }
}

LRESULT FlutterWindow::HandleNoteCopyData(HWND sender,
                                          const COPYDATASTRUCT* cds) {
  if (cds == nullptr || is_quitting_) {
    return FALSE;
  }
  switch (cds->dwData) {
    case kCopyDataNoteReady: {
      if (sender != nullptr && ::IsWindow(sender)) {
        note_hwnd_ = sender;
        if (GetHandle() != nullptr) {
          ::PostMessageW(GetHandle(), kMsgFlushPendingNoteState, 0, 0);
        }
      }
      return TRUE;
    }
    case kCopyDataNoteAction: {
      if (window_host_channel_ && cds->lpData != nullptr && cds->cbData > 0) {
        std::string json(static_cast<const char*>(cds->lpData), cds->cbData);
        window_host_channel_->InvokeMethod(
            "onDesktopNoteActionJson",
            std::make_unique<flutter::EncodableValue>(std::move(json)));
      }
      return TRUE;
    }
    case kCopyDataNoteBounds: {
      if (cds->cbData == sizeof(DesktopNoteBoundsMsg) &&
          cds->lpData != nullptr) {
        DesktopNoteBoundsMsg msg;
        std::memcpy(&msg, cds->lpData, sizeof(msg));
        pending_note_config_.has_position = 1;
        pending_note_config_.x = msg.x;
        pending_note_config_.y = msg.y;
        pending_note_config_.width_dp = msg.width_dp;
        pending_note_config_.height_dp = msg.height_dp;
        if (window_host_channel_) {
          flutter::EncodableMap bounds;
          bounds[flutter::EncodableValue("x")] = flutter::EncodableValue(msg.x);
          bounds[flutter::EncodableValue("y")] = flutter::EncodableValue(msg.y);
          bounds[flutter::EncodableValue("width")] =
              flutter::EncodableValue(msg.width_dp);
          bounds[flutter::EncodableValue("height")] =
              flutter::EncodableValue(msg.height_dp);
          window_host_channel_->InvokeMethod(
              "onDesktopNoteBoundsChanged",
              std::make_unique<flutter::EncodableValue>(bounds));
        }
        return TRUE;
      }
      return FALSE;
    }
    default:
      return FALSE;
  }
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  // Win32Window::Create calls Destroy before creating the new window.
  has_shown_initially_ = false;
  is_quitting_ = false;
  intercept_close_requests_ = false;
  close_request_pending_ = false;

  if (GetHandle() != nullptr) {
    ::SetPropW(GetHandle(), window_marker_.c_str(),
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
        if (method == "setCloseRequestHandlerEnabled") {
          if (call.arguments() == nullptr ||
              !std::holds_alternative<bool>(*call.arguments())) {
            result->Error("invalid_arguments", "Expected a boolean value.");
            return;
          }
          const bool enabled = std::get<bool>(*call.arguments());
          if (enabled && is_quitting_) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          intercept_close_requests_ = enabled;
          if (!intercept_close_requests_) {
            close_request_pending_ = false;
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "completeCloseRequest") {
          close_request_pending_ = false;
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "showAndFocus") {
          BringToFront();
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "ensureInitialWindowShown") {
          if (!is_quitting_ && !has_shown_initially_) {
            BringToFront();
          }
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
        if (method == "openDesktopNote") {
          if (is_quitting_ || call.arguments() == nullptr ||
              !std::holds_alternative<flutter::EncodableMap>(
                  *call.arguments())) {
            result->Success(flutter::EncodableValue(false));
            return;
          }
          const auto& args =
              std::get<flutter::EncodableMap>(*call.arguments());
          DesktopNoteConfig config = {};
          config.has_position = ReadMapBool(args, "hasPosition", false) ? 1 : 0;
          config.x = ReadMapInt(args, "x", 0);
          config.y = ReadMapInt(args, "y", 0);
          config.width_dp = ReadMapInt(args, "width", 320);
          config.height_dp = ReadMapInt(args, "height", 440);
          config.always_on_top =
              ReadMapBool(args, "alwaysOnTop", false) ? 1 : 0;
          config.locked = ReadMapBool(args, "locked", false) ? 1 : 0;
          config.opacity_percent = ReadMapInt(args, "opacityPercent", 96);
          config.activate_on_open =
              ReadMapBool(args, "activateOnOpen", true) ? 1 : 0;

          auto snap_it = args.find(flutter::EncodableValue("snapshotJson"));
          if (snap_it != args.end() &&
              std::holds_alternative<std::string>(snap_it->second)) {
            pending_note_snapshot_json_ =
                std::get<std::string>(snap_it->second);
          }

          pending_note_config_ = config;
          note_open_pending_ = true;
          note_open_delivered_ = false;

          const bool ok = EnsureDesktopNoteProcess();
          if (ok && note_hwnd_ != nullptr && ::IsWindow(note_hwnd_)) {
            SendPendingNoteState();
          }
          result->Success(flutter::EncodableValue(ok));
          return;
        }
        if (method == "hideDesktopNote") {
          note_open_pending_ = false;
          note_open_delivered_ = false;
          HideDesktopNoteChild();
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "updateDesktopNoteWindow") {
          if (call.arguments() != nullptr &&
              std::holds_alternative<flutter::EncodableMap>(
                  *call.arguments())) {
            const auto& args =
                std::get<flutter::EncodableMap>(*call.arguments());
            DesktopNoteStyle style = {};
            style.always_on_top =
                ReadMapBool(args, "alwaysOnTop", false) ? 1 : 0;
            style.locked = ReadMapBool(args, "locked", false) ? 1 : 0;
            style.opacity_percent = ReadMapInt(args, "opacityPercent", 96);

            pending_note_config_.always_on_top = style.always_on_top;
            pending_note_config_.locked = style.locked;
            pending_note_config_.opacity_percent = style.opacity_percent;

            if (note_hwnd_ != nullptr && ::IsWindow(note_hwnd_)) {
              SendCopyDataTimeout(note_hwnd_, GetHandle(), kCopyDataUpdateStyle,
                                  &style, sizeof(style), 500);
            }
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "resizeDesktopNoteWidth") {
          if (call.arguments() != nullptr &&
              std::holds_alternative<flutter::EncodableMap>(
                  *call.arguments())) {
            const auto& args =
                std::get<flutter::EncodableMap>(*call.arguments());
            DesktopNoteResizeMsg msg = {};
            msg.width_dp = ReadMapInt(args, "width", 320);
            msg.anchor_nearest_edge =
                ReadMapBool(args, "anchorNearestEdge", true) ? 1 : 0;
            pending_note_config_.width_dp = msg.width_dp;
            if (note_hwnd_ != nullptr && ::IsWindow(note_hwnd_)) {
              SendCopyDataTimeout(note_hwnd_, GetHandle(), kCopyDataResizeNote,
                                  &msg, sizeof(msg), 500);
            }
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "pushDesktopNoteSnapshot") {
          if (call.arguments() != nullptr &&
              std::holds_alternative<std::string>(*call.arguments())) {
            pending_note_snapshot_json_ =
                std::get<std::string>(*call.arguments());
            if (note_hwnd_ != nullptr && ::IsWindow(note_hwnd_)) {
              SendCopyDataString(note_hwnd_, GetHandle(), kCopyDataPushSnapshot,
                                 pending_note_snapshot_json_, 500);
            }
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "launchHiddenUpdater") {
          bool launched = false;
          if (call.arguments() != nullptr &&
              std::holds_alternative<flutter::EncodableMap>(
                  *call.arguments())) {
            const auto& args =
                std::get<flutter::EncodableMap>(*call.arguments());
            const std::wstring working_dir =
                Utf8ToWide(ReadMapString(args, "workingDirectory"));
            const std::wstring script_name =
                Utf8ToWide(ReadMapString(args, "scriptFileName"));
            launched = LaunchHiddenPowerShellScript(working_dir, script_name);
          }
          result->Success(flutter::EncodableValue(launched));
          return;
        }
        if (method == "hideForExit") {
          is_quitting_ = true;
          intercept_close_requests_ = false;
          close_request_pending_ = false;
          note_open_pending_ = false;
          HideDesktopNoteChild();
          HWND hwnd = GetHandle();
          if (hwnd != nullptr) {
            ::RemovePropW(hwnd, window_marker_.c_str());
            ::ShowWindow(hwnd, SW_HIDE);
          }
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "quitApplication") {
          is_quitting_ = true;
          intercept_close_requests_ = false;
          close_request_pending_ = false;
          TerminateDesktopNoteChild();
          HWND hwnd = GetHandle();
          if (hwnd != nullptr) {
            ::RemovePropW(hwnd, window_marker_.c_str());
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

  // Zero-flash startup:
  // - Normal launches reveal the already-rasterized window on the exact first
  //   Flutter frame callback (0ms extra delay, zero white flash).
  // - `--minimized` launches stay completely hidden until Dart explicitly
  //   shows the window (e.g., tray click or tray-init failure fallback).
  if (!start_minimized_) {
    flutter_controller_->engine()->SetNextFrameCallback([this]() {
      if (!is_quitting_ && !has_shown_initially_) {
        BringToFront();
      }
    });
  }
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  is_quitting_ = true;
  TerminateDesktopNoteChild();
  window_host_channel_.reset();
  if (GetHandle() != nullptr) {
    ::RemovePropW(GetHandle(), window_marker_.c_str());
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
  if (message == WM_COPYDATA) {
    return HandleNoteCopyData(
        reinterpret_cast<HWND>(wparam),
        reinterpret_cast<const COPYDATASTRUCT*>(lparam));
  }

  if (message == kMsgFlushPendingNoteState) {
    SendPendingNoteState();
    if (!is_quitting_ && window_host_channel_) {
      window_host_channel_->InvokeMethod("onDesktopNoteReady", nullptr);
    }
    return 0;
  }

  if (activate_window_message_ != 0 && message == activate_window_message_) {
    if (!is_quitting_) {
      BringToFront();
    }
    return 0;
  }

  // Ask the registered Flutter UI before plugins can consume WM_CLOSE. The UI
  // selects hide, exit, or cancel; explicit exit bypasses this request path.
  if (message == WM_CLOSE) {
    if (intercept_close_requests_ && !is_quitting_ && window_host_channel_) {
      if (!close_request_pending_) {
        close_request_pending_ = true;
        window_host_channel_->InvokeMethod("onCloseRequested", nullptr);
      }
      return 0;
    }
    is_quitting_ = true;
    if (hwnd != nullptr) {
      ::RemovePropW(hwnd, window_marker_.c_str());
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
    case WM_GETMINMAXINFO: {
      auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
      if (mmi != nullptr && hwnd != nullptr) {
        HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
        UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
        double scale = dpi > 0 ? (dpi / 96.0) : 1.0;
        int min_width = kMinWindowWidth;
#if defined(PLANTREE_DEV_BUILD)
        if (PlanningLabSide() != 0) {
          min_width = 360;
        }
#endif
        mmi->ptMinTrackSize.x = static_cast<LONG>(min_width * scale);
        mmi->ptMinTrackSize.y = static_cast<LONG>(kMinWindowHeight * scale);
        return 0;
      }
      break;
    }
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
