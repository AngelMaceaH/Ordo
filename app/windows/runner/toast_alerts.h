#ifndef RUNNER_TOAST_ALERTS_H_
#define RUNNER_TOAST_ALERTS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>

// Shows Windows notifications for the Dart side (channel "ordo/alerts", see
// channel_system_alerts.dart) and brings the app back when one is clicked.
class ToastAlerts {
 public:
  // Posted to the window when a notification is clicked: Windows reports the
  // click on another thread.
  static constexpr UINT kActivatedMessage = WM_APP + 1;

  ToastAlerts(flutter::BinaryMessenger* messenger, HWND window);
  ~ToastAlerts();

  // Tells Dart what was clicked, and brings the window to the front unless it
  // was a button that needs no window. |lparam| comes with the message.
  void OnActivated(LPARAM lparam);

 private:
  // With an |id| the notification has buttons to confirm or discard it.
  // With |water| it is the reminder to drink, and that is its button.
  // False when the user or the system has notifications turned off.
  bool Show(const std::string& title, const std::string& body,
            const std::string& id, const std::string& water);

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_TOAST_ALERTS_H_
