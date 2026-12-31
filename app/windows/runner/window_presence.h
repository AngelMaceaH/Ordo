#ifndef RUNNER_WINDOW_PRESENCE_H_
#define RUNNER_WINDOW_PRESENCE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <optional>

// Argument of the start with Windows: no window, only the tray icon.
inline constexpr char kBackgroundArgument[] = "--background";

// Asks the running instance to show itself.
UINT ShowInstanceMessage();

// Shows the window, wherever it was, in front of the others.
void BringToFront(HWND window);

// Keeps Ordo running next to the clock when its window is closed, and starts
// it with Windows (channel "ordo/window", see channel_window_presence.dart).
class WindowPresence {
 public:
  // |background|: started without a window, so the icon is there from the
  // start.
  WindowPresence(flutter::BinaryMessenger* messenger, HWND window,
                 bool background);
  ~WindowPresence();

  // Handles the icon's messages and the window's close button.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

  // Closes Ordo, also when it would stay next to the clock. Posted:
  // destroying the window destroys this object.
  void Quit();

 private:
  void SetKeepOpen(bool keep_open);
  void AddIcon();
  void RemoveIcon();
  void ShowMenu();

  HWND window_;
  bool keep_open_ = false;
  UINT taskbar_created_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_WINDOW_PRESENCE_H_
