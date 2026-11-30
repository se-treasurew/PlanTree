#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

#include "desktop_note_window.h"
#include "win32_window.h"

inline constexpr wchar_t kPlanTreeMutexName[] =
    L"Local\\com.plantree.app.single_instance_v1";
inline constexpr wchar_t kPlanTreeActivateMessageName[] =
    L"com.plantree.app.activate_window";
inline constexpr wchar_t kPlanTreeWindowPropName[] =
    L"com.plantree.app.window_marker";
inline constexpr wchar_t kPlanTreeWindowTitle[] = L"PlanTree";

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // When |start_minimized| is true, the window stays hidden for silent tray
  // startup until explicitly shown by Dart.
  explicit FlutterWindow(const flutter::DartProject& project,
                         bool start_minimized = false);
  virtual ~FlutterWindow();

  // Transfers ownership of the single-instance mutex so it can be released
  // immediately when shutdown begins, eliminating quit-then-relaunch races.
  void SetSingleInstanceMutex(HANDLE mutex_handle);
  void ReleaseSingleInstanceMutex();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void BringToFront();

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Custom Win32 message registered to bring the existing instance to front.
  UINT activate_window_message_ = 0;

  // UI-mediated closing and shutdown flags avoiding plugin WndProc races.
  bool start_minimized_ = false;
  bool has_shown_initially_ = false;
  bool intercept_close_requests_ = false;
  bool close_request_pending_ = false;
  bool is_quitting_ = false;
  HANDLE single_instance_mutex_ = nullptr;

  // Channel bridging native HWND lifecycle commands & resume events with Dart.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_host_channel_;

  // Optional secondary frameless Desktop Today Note window (lazy-created).
  std::unique_ptr<DesktopNoteWindow> desktop_note_window_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
