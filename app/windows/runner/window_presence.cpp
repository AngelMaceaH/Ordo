#include "window_presence.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <string>

#include "app_updates.h"
#include "resource.h"

namespace {

using flutter::EncodableValue;

constexpr UINT kTrayMessage = WM_APP + 2;
constexpr UINT kTrayId = 1;
constexpr UINT kMenuOpen = 1;
constexpr UINT kMenuExit = 2;
constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kRunName[] = L"Ordo";

// Debug builds get their own entry in every shared name, to coexist with the
// installed app.
#ifdef _DEBUG
constexpr wchar_t kShowMessage[] = L"Ordo.Show.Debug";
#else
constexpr wchar_t kShowMessage[] = L"Ordo.Show";
#endif

// Empty when the path does not fit.
std::wstring StartCommand() {
  // Each update has its own folder; the launcher stays.
  const std::wstring launcher = LauncherPath();
  if (!launcher.empty()) return L"\"" + launcher + L"\" --background";
  wchar_t exe[MAX_PATH];
  const DWORD length = ::GetModuleFileNameW(nullptr, exe, MAX_PATH);
  if (length == 0 || length == MAX_PATH) return L"";
  return L"\"" + std::wstring(exe) + L"\" --background";
}

bool StartsWithWindows() {
  wchar_t value[MAX_PATH * 2];
  DWORD size = sizeof(value);
  return ::RegGetValueW(HKEY_CURRENT_USER, kRunKey, kRunName, RRF_RT_REG_SZ,
                        nullptr, value, &size) == ERROR_SUCCESS &&
         StartCommand() == value;
}

bool SetStartWithWindows(bool start) {
  if (!start) {
    const LSTATUS status =
        ::RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, kRunName);
    return status == ERROR_SUCCESS || status == ERROR_FILE_NOT_FOUND;
  }
  const std::wstring command = StartCommand();
  return !command.empty() &&
         ::RegSetKeyValueW(
             HKEY_CURRENT_USER, kRunKey, kRunName, REG_SZ, command.c_str(),
             static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t))) ==
             ERROR_SUCCESS;
}

NOTIFYICONDATAW IconData(HWND window) {
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window;
  data.uID = kTrayId;
  return data;
}

}  // namespace

UINT ShowInstanceMessage() {
  static const UINT message = ::RegisterWindowMessageW(kShowMessage);
  return message;
}

void BringToFront(HWND window) {
  ::ShowWindow(window, ::IsIconic(window) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window);
}

WindowPresence::WindowPresence(flutter::BinaryMessenger* messenger,
                               HWND window, bool background)
    : window_(window),
      taskbar_created_(::RegisterWindowMessageW(L"TaskbarCreated")),
      channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "ordo/window",
          &flutter::StandardMethodCodec::GetInstance())) {
  if (background) SetKeepOpen(true);
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* value =
        call.arguments() ? std::get_if<bool>(call.arguments()) : nullptr;
    if (call.method_name() == "startsWithWindows") {
      result->Success(EncodableValue(StartsWithWindows()));
    } else if (call.method_name() == "setStartWithWindows" && value) {
      result->Success(EncodableValue(SetStartWithWindows(*value)));
    } else if (call.method_name() == "setKeepOpen" && value) {
      SetKeepOpen(*value);
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
}

WindowPresence::~WindowPresence() {
  channel_->SetMethodCallHandler(nullptr);
  RemoveIcon();
}

std::optional<LRESULT> WindowPresence::HandleMessage(UINT message,
                                                     WPARAM wparam,
                                                     LPARAM lparam) {
  if (message == ShowInstanceMessage()) {
    BringToFront(window_);
    return 0;
  }
  // Explorer restarted and forgot the icon.
  if (message == taskbar_created_ && keep_open_) {
    AddIcon();
    return 0;
  }
  if (message == WM_CLOSE && keep_open_) {
    ::ShowWindow(window_, SW_HIDE);
    return 0;
  }
  if (message == kTrayMessage) {
    if (lparam == WM_LBUTTONUP) BringToFront(window_);
    if (lparam == WM_RBUTTONUP) ShowMenu();
    return 0;
  }
  return std::nullopt;
}

void WindowPresence::SetKeepOpen(bool keep_open) {
  if (keep_open == keep_open_) return;
  keep_open_ = keep_open;
  if (keep_open) {
    AddIcon();
    return;
  }
  RemoveIcon();
  // Without the icon there would be no way back to a hidden window.
  if (!::IsWindowVisible(window_)) ::ShowWindow(window_, SW_SHOW);
}

void WindowPresence::AddIcon() {
  NOTIFYICONDATAW data = IconData(window_);
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
      LR_SHARED));
  ::wcscpy_s(data.szTip, L"Ordo");
  ::Shell_NotifyIconW(NIM_ADD, &data);
}

void WindowPresence::RemoveIcon() {
  NOTIFYICONDATAW data = IconData(window_);
  ::Shell_NotifyIconW(NIM_DELETE, &data);
}

void WindowPresence::ShowMenu() {
  const HMENU menu = ::CreatePopupMenu();
  if (!menu) return;
  ::AppendMenuW(menu, MF_STRING, kMenuOpen, L"Abrir Ordo");
  ::AppendMenuW(menu, MF_STRING, kMenuExit, L"Salir");
  ::SetMenuDefaultItem(menu, kMenuOpen, FALSE);
  POINT cursor;
  ::GetCursorPos(&cursor);
  // Without this the menu stays when clicking elsewhere.
  ::SetForegroundWindow(window_);
  const UINT choice = ::TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                       cursor.x, cursor.y, 0, window_, nullptr);
  ::DestroyMenu(menu);
  if (choice == kMenuOpen) BringToFront(window_);
  if (choice == kMenuExit) Quit();
}

void WindowPresence::Quit() {
  keep_open_ = false;
  ::PostMessageW(window_, WM_CLOSE, 0, 0);
}
