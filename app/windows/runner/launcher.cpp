// The Ordo that shortcuts open. Every version lives in its own folder next to
// this program (app-9, app-10...), and this opens the newest. An update only
// adds a folder, so an interrupted one leaves the installed version as it was.

#include <windows.h>

#include <algorithm>
#include <cwchar>
#include <filesystem>
#include <string>
#include <system_error>
#include <vector>

#include "exit_codes.h"

namespace {

namespace fs = std::filesystem;

// How long to watch whether a version starts.
constexpr DWORD kStartMilliseconds = 10000;

// Whether it ended before opening the user's data. After that an older
// version must not follow: the data may already have its new form.
bool NeverStarted(DWORD exit_code) {
  switch (exit_code) {
    case kNotStartedExitCode:
    case 0xC000007B:  // Damaged file.
    case 0xC0000135:  // Missing library.
    case 0xC0000139:  // Library of another version.
    case 0xC0000142:  // Library that failed to load.
      return true;
    default:
      return false;
  }
}

struct Version {
  int code;
  fs::path exe;
};

// The number of "app-<number>", or 0. Folders half written have other names.
int CodeOf(const std::wstring& name) {
  constexpr wchar_t kPrefix[] = L"app-";
  if (name.rfind(kPrefix, 0) != 0) return 0;
  const std::wstring digits = name.substr(4);
  if (digits.empty() || digits.size() > 9 ||
      digits.find_first_not_of(L"0123456789") != std::wstring::npos) {
    return 0;
  }
  return static_cast<int>(std::wcstol(digits.c_str(), nullptr, 10));
}

// Newest first.
std::vector<Version> InstalledVersions(const fs::path& root) {
  std::vector<Version> versions;
  std::error_code error;
  for (fs::directory_iterator it(root, error), end; !error && it != end;
       it.increment(error)) {
    const int code = CodeOf(it->path().filename().wstring());
    const fs::path exe = it->path() / L"ordo.exe";
    std::error_code missing;
    if (code > 0 && fs::exists(exe, missing)) versions.push_back({code, exe});
  }
  std::sort(versions.begin(), versions.end(),
            [](const Version& a, const Version& b) { return a.code > b.code; });
  return versions;
}

// False when it does not start.
bool Run(const fs::path& exe, const std::wstring& arguments) {
  std::wstring command = L"\"" + exe.wstring() + L"\"";
  if (!arguments.empty()) command += L" " + arguments;
  STARTUPINFOW startup = {};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process = {};
  if (!::CreateProcessW(exe.c_str(), command.data(), nullptr, nullptr, FALSE, 0,
                        nullptr, exe.parent_path().c_str(), &startup,
                        &process)) {
    return false;
  }
  ::CloseHandle(process.hThread);
  DWORD code = EXIT_SUCCESS;
  if (::WaitForSingleObject(process.hProcess, kStartMilliseconds) ==
      WAIT_OBJECT_0) {
    ::GetExitCodeProcess(process.hProcess, &code);
  }
  ::CloseHandle(process.hProcess);
  return !NeverStarted(code);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE, _In_opt_ HINSTANCE,
                      _In_ wchar_t* arguments, _In_ int) {
  wchar_t self[MAX_PATH];
  const DWORD length = ::GetModuleFileNameW(nullptr, self, MAX_PATH);
  if (length > 0 && length < MAX_PATH) {
    // A missing library is told by an exit code, not by a window.
    ::SetErrorMode(SEM_FAILCRITICALERRORS);
    for (const auto& version :
         InstalledVersions(fs::path(self).parent_path())) {
      if (Run(version.exe, arguments)) return EXIT_SUCCESS;
    }
  }
  ::MessageBoxW(nullptr,
                L"No se pudo abrir Ordo. Vuelve a instalarlo con el último "
                L"ZIP; tus datos se conservan.",
                L"Ordo", MB_OK | MB_ICONWARNING);
  return EXIT_FAILURE;
}
