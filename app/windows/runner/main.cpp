#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>

#include "app_updates.h"
#include "exit_codes.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

#ifdef _DEBUG
constexpr wchar_t kInstanceName[] = L"Local\\Ordo.Instance.Debug";
#else
constexpr wchar_t kInstanceName[] = L"Local\\Ordo.Instance";
#endif

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();
  const bool background =
      std::find(command_line_arguments.begin(), command_line_arguments.end(),
                kBackgroundArgument) != command_line_arguments.end();

  // With the window closed Ordo is still running: opening it again shows that
  // one instead of a second app over the same data. Released on exit.
  HANDLE instance_mutex = ::CreateMutexW(nullptr, FALSE, kInstanceName);
  bool running = ::GetLastError() == ERROR_ALREADY_EXISTS;
  if (std::find(command_line_arguments.begin(), command_line_arguments.end(),
                kAfterUpdateArgument) != command_line_arguments.end()) {
    // The version that installed this one is closing.
    for (int tries = 0; running && tries < 200; ++tries) {
      if (instance_mutex) ::CloseHandle(instance_mutex);
      ::Sleep(100);
      instance_mutex = ::CreateMutexW(nullptr, FALSE, kInstanceName);
      running = ::GetLastError() == ERROR_ALREADY_EXISTS;
    }
  }
  if (running) {
    if (!background) {
      ::AllowSetForegroundWindow(ASFW_ANY);
      ::PostMessageW(HWND_BROADCAST, ShowInstanceMessage(), 0, 0);
    }
    return EXIT_SUCCESS;
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, background);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Ordo", origin, size)) {
    return kNotStartedExitCode;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
