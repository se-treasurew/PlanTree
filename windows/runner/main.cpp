#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>
#include <cctype>
#include <cstdint>
#include <string>

#include "desktop_note_window.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

std::string NormalizeArg(const std::string& raw) {
  std::string lower;
  lower.reserve(raw.size());
  for (unsigned char ch : raw) {
    if (!std::isspace(ch)) {
      lower.push_back(static_cast<char>(std::tolower(ch)));
    }
  }
  return lower;
}

bool HasMinimizedArgument(const std::vector<std::string>& args) {
  for (const std::string& raw : args) {
    if (NormalizeArg(raw) == "--minimized") {
      return true;
    }
  }
  return false;
}

bool HasDesktopNoteArgument(const std::vector<std::string>& args) {
  for (const std::string& raw : args) {
    if (NormalizeArg(raw) == "--desktop-note") {
      return true;
    }
  }
  return false;
}

HWND ParseHostHwndArgument(const std::vector<std::string>& args) {
  constexpr const char* kPrefix = "--host-hwnd=";
  constexpr size_t kPrefixLen = 12;
  for (const std::string& raw : args) {
    const std::string lower = NormalizeArg(raw);
    if (lower.rfind(kPrefix, 0) == 0 && lower.size() > kPrefixLen) {
      try {
        const long long value = std::stoll(lower.substr(kPrefixLen));
        return reinterpret_cast<HWND>(static_cast<intptr_t>(value));
      } catch (...) {
        return nullptr;
      }
    }
  }
  return nullptr;
}

BOOL CALLBACK FindPlanTreeWindowProc(HWND hwnd, LPARAM lparam) {
  if (::GetPropW(hwnd, kPlanTreeWindowPropName) != nullptr) {
    *reinterpret_cast<HWND*>(lparam) = hwnd;
    return FALSE;
  }
  return TRUE;
}

HWND FindExistingPlanTreeWindow() {
  HWND found = nullptr;
  ::EnumWindows(FindPlanTreeWindowProc, reinterpret_cast<LPARAM>(&found));
  if (found != nullptr) {
    return found;
  }
  return ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", kPlanTreeWindowTitle);
}

HWND WaitForExistingPlanTreeWindow() {
  // Retry briefly in case the primary instance is mid-OnCreate.
  for (int attempt = 0; attempt < 10; ++attempt) {
    HWND existing = FindExistingPlanTreeWindow();
    if (existing != nullptr) {
      return existing;
    }
    ::Sleep(50);
  }
  return nullptr;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  std::vector<std::string> command_line_arguments = GetCommandLineArguments();

  // Isolated child-process mode for the Desktop Today Note companion window:
  // runs `desktopNoteMain` as the sole FlutterEngine in this OS process so
  // ANGLE D3D11 contexts are never shared with the main panel. Must bypass the
  // single-instance mutex owned by the primary process.
  if (HasDesktopNoteArgument(command_line_arguments)) {
    HWND host_hwnd = ParseHostHwndArgument(command_line_arguments);
    if (host_hwnd == nullptr || !::IsWindow(host_hwnd)) {
      return EXIT_SUCCESS;
    }
    ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    DesktopNoteWindow note_window(host_hwnd);
    if (!note_window.Start()) {
      ::CoUninitialize();
      return EXIT_FAILURE;
    }
    ::MSG msg;
    while (::GetMessage(&msg, nullptr, 0, 0)) {
      ::TranslateMessage(&msg);
      ::DispatchMessage(&msg);
    }
    note_window.Destroy();
    ::CoUninitialize();
    return EXIT_SUCCESS;
  }

  // Single-instance guard: activate existing window (including tray-hidden
  // state) and exit immediately if another instance is already running.
  HANDLE single_instance_mutex =
      ::CreateMutexW(nullptr, TRUE, kPlanTreeMutexName);
  if (single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = WaitForExistingPlanTreeWindow();
    if (existing != nullptr) {
      DWORD pid = 0;
      ::GetWindowThreadProcessId(existing, &pid);
      if (pid != 0) {
        ::AllowSetForegroundWindow(pid);
      }
      const UINT activate_msg =
          ::RegisterWindowMessageW(kPlanTreeActivateMessageName);
      ::PostMessageW(existing, activate_msg, 0, 0);
    }
    ::CloseHandle(single_instance_mutex);
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  const bool start_minimized = HasMinimizedArgument(command_line_arguments);

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, start_minimized);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1200, 780);
  // Create first destroys any prior window. Adopt the mutex afterwards so
  // that cleanup cannot release the new instance's lock during startup.
  const bool window_created = window.Create(kPlanTreeWindowTitle, origin, size);
  window.SetSingleInstanceMutex(single_instance_mutex);
  if (!window_created) {
    window.ReleaseSingleInstanceMutex();
    ::CoUninitialize();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  window.ReleaseSingleInstanceMutex();
  ::CoUninitialize();
  return EXIT_SUCCESS;
}
