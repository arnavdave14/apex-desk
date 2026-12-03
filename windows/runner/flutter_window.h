#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>
#include <string>

#include "win32_window.h"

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
  void SetupWindowGuardChannel();
  void SetKioskLock(bool locked);
  bool PerformAutoPunchOut();

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // MethodChannel for kiosk lock & shutdown auto time-out.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      guard_channel_;

  // Cached backend credentials for synchronous WinHTTP punch-out on shutdown.
  std::string base_url_;
  std::string jwt_token_;
  bool should_auto_clock_out_ = false;
  bool punch_out_sent_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
