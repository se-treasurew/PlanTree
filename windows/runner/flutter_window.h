#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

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
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Custom Win32 message registered to bring the existing instance to front.
  UINT activate_window_message_ = 0;

  // Channel exposing the native HWND to Dart's window lifecycle adapter.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_host_channel_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
