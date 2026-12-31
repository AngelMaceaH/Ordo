#ifndef RUNNER_APP_UPDATES_H_
#define RUNNER_APP_UPDATES_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <functional>
#include <memory>
#include <string>

// Argument of the start after an update: the old version may still be closing.
inline constexpr char kAfterUpdateArgument[] = "--after-update";

// The program that opens the newest version (launcher.cpp). Empty when this
// app was not installed with it, as when it runs from the build folder.
std::wstring LauncherPath();

// Tells the installed version and restarts in the new one (channel
// "ordo/updates", see windows_update_installer.dart).
class AppUpdates {
 public:
  // |quit| closes this app.
  AppUpdates(flutter::BinaryMessenger* messenger, HWND window,
             std::function<void()> quit);
  ~AppUpdates();

 private:
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_APP_UPDATES_H_
