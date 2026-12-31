#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>

#include "app_updates.h"
#include "toast_alerts.h"
#include "win32_window.h"
#include "window_presence.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // With |background| the window stays hidden until the user asks for it.
  FlutterWindow(const flutter::DartProject& project, bool background);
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

  // Shows Windows notifications for the Dart side.
  std::unique_ptr<ToastAlerts> toast_alerts_;

  // Tray icon and start with Windows.
  std::unique_ptr<WindowPresence> presence_;

  // Restarts in a new version. After presence_, which it uses to close.
  std::unique_ptr<AppUpdates> updates_;

  const bool background_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
