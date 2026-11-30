#ifndef RUNNER_DESKTOP_NOTE_WINDOW_H_
#define RUNNER_DESKTOP_NOTE_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>

#include "desktop_note_ipc.h"

// Standalone frameless Win32 companion window running inside the dedicated
// `plantree.exe --desktop-note --host-hwnd=<HWND>` child process.
// Hosts `desktopNoteMain` as the sole FlutterEngine in this process so its
// ANGLE D3D11 / Impeller renderer is 100% isolated from the main panel.
class DesktopNoteWindow {
 public:
  explicit DesktopNoteWindow(HWND host_hwnd);
  ~DesktopNoteWindow();

  DesktopNoteWindow(const DesktopNoteWindow&) = delete;
  DesktopNoteWindow& operator=(const DesktopNoteWindow&) = delete;

  // Creates the hidden frameless window and starts the `desktopNoteMain`
  // Flutter engine. The window stays hidden until the host sends
  // `kCopyDataOpenNote` and the first Flutter frame renders.
  bool Start();

  void Hide();
  void Destroy();

  bool IsCreated() const { return hwnd_ != nullptr && ::IsWindow(hwnd_); }
  bool IsVisible() const { return IsCreated() && ::IsWindowVisible(hwnd_); }

 private:
  void HandleOpenNote(const DesktopNoteConfig& config);
  void HandleUpdateStyle(const DesktopNoteStyle& style);
  void HandleResizeNote(const DesktopNoteResizeMsg& msg);
  void HandlePushSnapshot(const std::string& snapshot_json);
  void ApplyPlacement(const DesktopNoteConfig& config);
  void ApplyZOrder(bool lift_above_desktop_if_needed);
  void ApplyOpacity();
  void ApplyDwmStyling();
  void InstallForegroundHook();
  void UninstallForegroundHook();
  void NotifyBoundsChanged();
  void FlushPendingSnapshot();
  void NotifyHostReady();
  void SendActionToHost(const std::string& action_json);
  void RevealIfReady();

  LRESULT HandleMessage(HWND hwnd,
                        UINT message,
                        WPARAM wparam,
                        LPARAM lparam) noexcept;
  LRESULT HandleCopyData(const COPYDATASTRUCT* cds);
  LRESULT HandleNcHitTest(HWND hwnd, LPARAM lparam) const noexcept;

  static LRESULT CALLBACK WndProc(HWND hwnd,
                                  UINT message,
                                  WPARAM wparam,
                                  LPARAM lparam) noexcept;
  static LRESULT CALLBACK ChildSubclassProc(HWND hwnd,
                                            UINT message,
                                            WPARAM wparam,
                                            LPARAM lparam,
                                            UINT_PTR subclass_id,
                                            DWORD_PTR ref_data) noexcept;
  static void CALLBACK ForegroundWinEventProc(HWINEVENTHOOK hook,
                                              DWORD event,
                                              HWND hwnd,
                                              LONG id_object,
                                              LONG id_child,
                                              DWORD event_thread,
                                              DWORD event_time) noexcept;

  HWND host_hwnd_ = nullptr;
  HWND hwnd_ = nullptr;
  HWND child_hwnd_ = nullptr;
  HWINEVENTHOOK foreground_hook_ = nullptr;

  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      client_channel_;

  bool always_on_top_ = false;
  bool locked_ = false;
  int opacity_percent_ = 100;
  bool client_ready_ = false;
  bool first_frame_rendered_ = false;
  bool want_visible_ = false;
  bool allow_zorder_lift_ = false;
  bool is_destroying_ = false;

  std::string last_snapshot_json_;
};

#endif  // RUNNER_DESKTOP_NOTE_WINDOW_H_
