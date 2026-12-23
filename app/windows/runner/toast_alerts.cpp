#include "toast_alerts.h"

#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Notifications.h>

#include <filesystem>

#include "window_presence.h"

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using namespace winrt::Windows::UI::Notifications;

// Identifies Ordo in Windows' notification settings. Must not change.
constexpr wchar_t kAppId[] = L"Ordo.Ordo";
constexpr wchar_t kAppKey[] = L"Software\\Classes\\AppUserModelId\\Ordo.Ordo";

// What Windows gives back when the reminder to drink water is clicked.
constexpr char kOpenWater[] = "water";

LSTATUS SetText(const wchar_t* name, const std::wstring& value) {
  return ::RegSetKeyValueW(
      HKEY_CURRENT_USER, kAppKey, name, REG_SZ, value.c_str(),
      static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t)));
}

// An app without an installer has to give Windows its name and icon, or its
// notifications are dropped.
void RegisterApp() {
  winrt::check_win32(SetText(L"DisplayName", L"Ordo"));
  wchar_t exe[MAX_PATH];
  const DWORD length = ::GetModuleFileNameW(nullptr, exe, MAX_PATH);
  if (length == 0 || length == MAX_PATH) return;
  const auto icon =
      std::filesystem::path(exe).parent_path() / L"data" / L"alert_icon.png";
  winrt::check_win32(SetText(L"IconUri", icon.wstring()));
}

bool TurnedOff(const ToastNotifier& notifier) {
  try {
    return notifier.Setting() != NotificationSetting::Enabled;
  } catch (const winrt::hresult_error& e) {
    // Windows has no setting for the app until its first notification.
    if (e.code() == HRESULT_FROM_WIN32(ERROR_NOT_FOUND)) return false;
    throw;
  }
}

void AddButton(const winrt::Windows::Data::Xml::Dom::XmlDocument& xml,
               const winrt::Windows::Data::Xml::Dom::XmlElement& actions,
               const wchar_t* label, const std::string& arguments) {
  const auto button = xml.CreateElement(L"action");
  button.SetAttribute(L"content", label);
  button.SetAttribute(L"arguments", winrt::to_hstring(arguments));
  button.SetAttribute(L"activationType", L"foreground");
  actions.AppendChild(button);
}

std::string Text(const EncodableMap& arguments, const char* key) {
  const auto it = arguments.find(EncodableValue(key));
  if (it == arguments.end()) return "";
  const auto* text = std::get_if<std::string>(&it->second);
  return text ? *text : "";
}

}  // namespace

ToastAlerts::ToastAlerts(flutter::BinaryMessenger* messenger, HWND window)
    : window_(window),
      channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "ordo/alerts",
          &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* arguments = std::get_if<EncodableMap>(call.arguments());
    if (call.method_name() != "show" || !arguments) {
      result->NotImplemented();
      return;
    }
    try {
      result->Success(EncodableValue(
          Show(Text(*arguments, "title"), Text(*arguments, "body"),
               Text(*arguments, "id"), Text(*arguments, "water"))));
    } catch (const winrt::hresult_error& e) {
      result->Error("toast", winrt::to_string(e.message()));
    }
  });
}

ToastAlerts::~ToastAlerts() { channel_->SetMethodCallHandler(nullptr); }

bool ToastAlerts::Show(const std::string& title, const std::string& body,
                       const std::string& id, const std::string& water) {
  RegisterApp();
  const auto notifier = ToastNotificationManager::CreateToastNotifier(kAppId);
  if (TurnedOff(notifier)) return false;

  winrt::Windows::Data::Xml::Dom::XmlDocument xml;
  xml.LoadXml(
      L"<toast><visual><binding template='ToastGeneric'><text/><text/>"
      L"</binding></visual></toast>");
  const auto lines = xml.GetElementsByTagName(L"text");
  lines.Item(0).AppendChild(xml.CreateTextNode(winrt::to_hstring(title)));
  lines.Item(1).AppendChild(xml.CreateTextNode(winrt::to_hstring(body)));

  if (!id.empty()) {
    const auto actions = xml.CreateElement(L"actions");
    AddButton(xml, actions, L"Confirmar", "confirm:" + id);
    AddButton(xml, actions, L"Descartar", "discard:" + id);
    xml.DocumentElement().AppendChild(actions);
  }

  if (!water.empty()) {
    xml.DocumentElement().SetAttribute(L"launch",
                                       winrt::to_hstring(kOpenWater));
    const auto actions = xml.CreateElement(L"actions");
    AddButton(xml, actions, winrt::to_hstring(water).c_str(), "water:drink");
    xml.DocumentElement().AppendChild(actions);
  }

  const ToastNotification toast(xml);
  toast.Activated([window = window_](const auto&, const auto& event) {
    const auto activated = event.template try_as<ToastActivatedEventArgs>();
    auto action = std::make_unique<std::string>(
        activated ? winrt::to_string(activated.Arguments()) : "");
    if (::PostMessageW(window, kActivatedMessage, 0,
                       reinterpret_cast<LPARAM>(action.get()))) {
      action.release();
    }
  });
  notifier.Show(toast);
  return true;
}

void ToastAlerts::OnActivated(LPARAM lparam) {
  const std::unique_ptr<std::string> action(
      reinterpret_cast<std::string*>(lparam));
  if (!action) return;
  if (action->empty() || *action == kOpenWater) BringToFront(window_);
  channel_->InvokeMethod("activated",
                         std::make_unique<EncodableValue>(*action));
}
