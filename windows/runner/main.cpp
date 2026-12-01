#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>
#include <cctype>
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <utility>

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

std::optional<std::wstring> ResolveProfile(
    const std::vector<std::string>& args) {
  constexpr std::string_view kOption = "--dev-instance";
  constexpr std::string_view kNamedOption = "--dev-instance=";
  std::optional<std::wstring> sandbox;
  for (size_t index = 0; index < args.size(); ++index) {
    const std::string_view argument = args[index];
    if (argument != kOption && argument.rfind(kNamedOption, 0) != 0) {
      continue;
    }
    if (sandbox.has_value()) {
      return std::nullopt;
    }

    std::string_view name;
    if (argument != kOption) {
      name = argument.substr(kNamedOption.size());
    } else if (index + 1 < args.size() &&
               args[index + 1].rfind("-", 0) != 0) {
      name = args[++index];
    } else {
      sandbox = L"dev";
      continue;
    }

    if (name.empty() || name.size() > 32) {
      return std::nullopt;
    }
    std::wstring normalized = L"dev-";
    for (char character : name) {
      if (character >= 'A' && character <= 'Z') {
        character = static_cast<char>(character - 'A' + 'a');
      }
      if ((character < 'a' || character > 'z') &&
          (character < '0' || character > '9') &&
          character != '-' && character != '_') {
        return std::nullopt;
      }
      normalized.push_back(static_cast<wchar_t>(character));
    }
    sandbox = std::move(normalized);
  }
#if defined(PLANTREE_DEV_BUILD)
  return sandbox.value_or(L"dev");
#else
  return sandbox.value_or(L"prod");
#endif
}

struct WindowLookup {
  const std::wstring& marker;
  HWND result = nullptr;
};

BOOL CALLBACK FindPlanTreeWindowProc(HWND hwnd, LPARAM lparam) {
  auto& lookup = *reinterpret_cast<WindowLookup*>(lparam);
  if (::GetPropW(hwnd, lookup.marker.c_str()) != nullptr) {
    lookup.result = hwnd;
    return FALSE;
  }
  return TRUE;
}

HWND FindExistingPlanTreeWindow(const std::wstring& marker,
                                const std::wstring& title) {
  WindowLookup lookup{marker};
  ::EnumWindows(FindPlanTreeWindowProc, reinterpret_cast<LPARAM>(&lookup));
  if (lookup.result != nullptr) {
    return lookup.result;
  }
  return ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", title.c_str());
}

HWND WaitForExistingPlanTreeWindow(const std::wstring& marker,
                                   const std::wstring& title) {
  // Retry briefly in case the primary instance is mid-OnCreate.
  for (int attempt = 0; attempt < 10; ++attempt) {
    HWND existing = FindExistingPlanTreeWindow(marker, title);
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

  // Set this before starting Flutter. The companion inherits it from the
  // primary process, and Dart opens the database for the same identity.
  const auto profile = ResolveProfile(command_line_arguments);
  if (!profile ||
      !::SetEnvironmentVariableW(L"PLANTREE_EFFECTIVE_PROFILE",
                                 profile->c_str())) {
    ::OutputDebugStringW(L"PlanTree: invalid development profile.\n");
    return EXIT_FAILURE;
  }
  const bool production = *profile == L"prod";
  const std::wstring suffix = production ? L"" : L"." + *profile;
  const std::wstring mutex_name = kPlanTreeMutexName + suffix;
  const std::wstring window_marker = kPlanTreeWindowPropName + suffix;
  const std::wstring activate_message_name = kPlanTreeActivateMessageName + suffix;
  std::wstring title = kPlanTreeWindowTitle;
  if (!production) {
    title += L" [" + *profile + L"]";
  }
  const UINT activate_message =
      ::RegisterWindowMessageW(activate_message_name.c_str());
  if (activate_message == 0) {
    return EXIT_FAILURE;
  }

  // Single-instance guard: activate existing window (including tray-hidden
  // state) and exit immediately if another process uses this profile.
  HANDLE single_instance_mutex =
      ::CreateMutexW(nullptr, TRUE, mutex_name.c_str());
  if (single_instance_mutex == nullptr) {
    return EXIT_FAILURE;
  }
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = WaitForExistingPlanTreeWindow(window_marker, title);
    if (existing != nullptr) {
      DWORD pid = 0;
      ::GetWindowThreadProcessId(existing, &pid);
      if (pid != 0) {
        ::AllowSetForegroundWindow(pid);
      }
      ::PostMessageW(existing, activate_message, 0, 0);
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

  FlutterWindow window(project, start_minimized, window_marker,
                       activate_message);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1200, 780);
  // Create first destroys any prior window. Adopt the mutex afterwards so
  // that cleanup cannot release the new instance's lock during startup.
  const bool window_created = window.Create(title, origin, size);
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
