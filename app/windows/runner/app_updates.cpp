#include "app_updates.h"

#include <flutter/standard_method_codec.h>
#include <propkey.h>
#include <propvarutil.h>
#include <shobjidl.h>
#include <winrt/base.h>

#include <filesystem>
#include <system_error>
#include <utility>

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

bool Restart() {
  const std::wstring launcher = LauncherPath();
  if (launcher.empty()) return false;
  std::wstring command =
      L"\"" + launcher + L"\" " +
      std::wstring(std::begin(kAfterUpdateArgument),
                   std::end(kAfterUpdateArgument) - 1);
  // Not this version's folder: being in use, it could not be deleted.
  const auto folder = std::filesystem::path(launcher).parent_path();
  STARTUPINFOW startup = {};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process = {};
  if (!::CreateProcessW(launcher.c_str(), command.data(), nullptr, nullptr,
                        FALSE, 0, nullptr, folder.c_str(), &startup,
                        &process)) {
    return false;
  }
  // Lets the new version come to the front.
  ::AllowSetForegroundWindow(ASFW_ANY);
  ::CloseHandle(process.hThread);
  ::CloseHandle(process.hProcess);
  return true;
}

void SetText(IPropertyStore* store, const PROPERTYKEY& key,
             const std::wstring& text) {
  PROPVARIANT value;
  if (FAILED(::InitPropVariantFromString(text.c_str(), &value))) return;
  store->SetValue(key, value);
  ::PropVariantClear(&value);
}

// Pinning the window to the taskbar has to pin the launcher: the folder of
// this version goes away with the next one.
void PinLauncher(HWND window) {
  const std::wstring launcher = LauncherPath();
  if (launcher.empty()) return;
  winrt::com_ptr<IPropertyStore> store;
  if (FAILED(::SHGetPropertyStoreForWindow(window,
                                           IID_PPV_ARGS(store.put())))) {
    return;
  }
  SetText(store.get(), PKEY_AppUserModel_RelaunchCommand,
          L"\"" + launcher + L"\"");
  SetText(store.get(), PKEY_AppUserModel_RelaunchDisplayNameResource, L"Ordo");
  SetText(store.get(), PKEY_AppUserModel_RelaunchIconResource,
          launcher + L",0");
  // Last: it applies the others.
  SetText(store.get(), PKEY_AppUserModel_ID, L"Ordo.Ordo");
}

}  // namespace

std::wstring LauncherPath() {
  wchar_t exe[MAX_PATH];
  const DWORD length = ::GetModuleFileNameW(nullptr, exe, MAX_PATH);
  if (length == 0 || length == MAX_PATH) return L"";
  const auto folder = std::filesystem::path(exe).parent_path();
  if (folder.filename().wstring().rfind(L"app-", 0) != 0) return L"";
  const auto launcher = folder.parent_path() / L"ordo.exe";
  std::error_code error;
  return std::filesystem::exists(launcher, error) ? launcher.wstring() : L"";
}

AppUpdates::AppUpdates(flutter::BinaryMessenger* messenger, HWND window,
                       std::function<void()> quit)
    : channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "ordo/updates",
          &flutter::StandardMethodCodec::GetInstance())) {
  PinLauncher(window);
  channel_->SetMethodCallHandler(
      [quit = std::move(quit)](const auto& call, auto result) {
        if (call.method_name() == "installed") {
          // "0.1.9+9", without the build number.
          const std::string version = FLUTTER_VERSION;
          result->Success(EncodableValue(EncodableMap{
              {EncodableValue("code"), EncodableValue(FLUTTER_VERSION_BUILD)},
              {EncodableValue("name"),
               EncodableValue(version.substr(0, version.find('+')))},
          }));
        } else if (call.method_name() == "restart") {
          const bool started = Restart();
          result->Success(EncodableValue(started));
          if (started) quit();
        } else {
          result->NotImplemented();
        }
      });
}

AppUpdates::~AppUpdates() { channel_->SetMethodCallHandler(nullptr); }
