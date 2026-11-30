#ifndef RUNNER_DESKTOP_NOTE_WINDOW_H_
#define RUNNER_DESKTOP_NOTE_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <functional>
#include <memory>

struct DesktopNoteConfig {
  int x = 0;
  int y = 0;
  int width_dp = 320;
  int height_dp = 440;
  bool has_position = false;
  bool always_on_top = false;
  bool locked = false;
  int opacity_percent = 96;
};

// Lightweight frameless Win32 companion window hosting PlanTree's Desktop Today
// Note (`desktopNoteMain` Dart entrypoint) inside the same process as the main
// window. Supports desktop-bottom pinning (Win10 + Win11 24H2+ `Win+D` safe),
// always-on-top toggle, position lock, layered opacity, and native edge resize.
class DesktopNoteWindow {
 public:
  using ClientActionCallback =
      std::function<void(const flutter::EncodableMap& payload)>;
  using BoundsChangedCallback =
      std::function<void(int x, int y, int width_dp, int height_dp)>;
  using ClientReadyCallback = std::function<void()>;

  DesktopNoteWindow(ClientActionCallback on_client_action,
                    BoundsChangedCallback on_bounds_changed,
                    ClientReadyCallback on_client_ready);
  ~DesktopNoteWindow();

  DesktopNoteWindow(const DesktopNoteWindow&) = delete;
  DesktopNoteWindow& operator=(const DesktopNoteWindow&) = delete;

  // Shows the note window, lazily creating its Win32 HWND & secondary Flutter
  // view controller on first call.
  bool OpenOrShow(const DesktopNoteConfig& config,
                  const flutter::EncodableValue* initial_snapshot);

  void Hide();
  void Destroy();

  void UpdateWindowStyle(bool always_on_top, bool locked, int opacity_percent);
  void PushSnapshot(const flutter::EncodableValue& snapshot);

  bool IsCreated() const { return hwnd_ != nullptr && ::IsWindow(hwnd_); }
  bool IsVisible() const { return IsCreated() && ::IsWindowVisible(hwnd_); }

 private:
  bool Create(const DesktopNoteConfig& config);
  void ApplyPlacement(const DesktopNoteConfig& config);
  void ApplyZOrder(bool lift_above_desktop_if_needed);
  void ApplyOpacity();
  void ApplyDwmStyling();
  void InstallForegroundHook();
  void UninstallForegroundHook();
  void NotifyBoundsChanged();
  void FlushPendingSnapshot();

  LRESULT HandleMessage(HWND hwnd,
                        UINT message,
                        WPARAM wparam,
                        LPARAM lparam) noexcept;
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

  ClientActionCallback on_client_action_;
  BoundsChangedCallback on_bounds_changed_;
  ClientReadyCallback on_client_ready_;

  HWND hwnd_ = nullptr;
  HWND child_hwnd_ = nullptr;
  HWINEVENTHOOK foreground_hook_ = nullptr;

  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      client_channel_;

  bool always_on_top_ = false;
  bool locked_ = false;
  int opacity_percent_ = 96;
  bool client_ready_ = false;
  bool has_shown_initially_ = false;
  bool allow_zorder_lift_ = false;
  bool is_destroying_ = false;

  std::unique_ptr<flutter::EncodableValue> last_snapshot_;
};

#endif  // RUNNER_DESKTOP_NOTE_WINDOW_H_
