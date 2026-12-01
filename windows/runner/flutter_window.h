#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>

#include "desktop_note_ipc.h"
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
  FlutterWindow(const flutter::DartProject& project, bool start_minimized,
                std::wstring window_marker, UINT activate_window_message);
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
  bool EnsureDesktopNoteProcess();
  void SendPendingNoteState();
  void HideDesktopNoteChild();
  void TerminateDesktopNoteChild();
  LRESULT HandleNoteCopyData(HWND sender, const COPYDATASTRUCT* cds);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Profile-specific window discovery and activation.
  const std::wstring window_marker_;
  const UINT activate_window_message_;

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

  // Isolated `--desktop-note` child process managed via a Win32 Job Object and
  // deadlock-free WM_COPYDATA IPC.
  HANDLE note_job_handle_ = nullptr;
  HANDLE note_process_handle_ = nullptr;
  HWND note_hwnd_ = nullptr;
  bool note_open_pending_ = false;
  bool note_open_delivered_ = false;
  DesktopNoteConfig pending_note_config_ = {};
  std::string pending_note_snapshot_json_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
