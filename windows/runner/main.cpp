#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cstdio>
#include <cstdlib>
#include <string>

#include "flutter_window.h"
#include "utils.h"

// Appends a wall-clock timestamped line to the same log the Dart side writes
// (tracker_quit.log) so native shutdown timing can be lined up with it.
static void NativeLog(const char* msg) {
  wchar_t* appdata = nullptr;
  size_t len = 0;
  if (_wdupenv_s(&appdata, &len, L"APPDATA") != 0 || appdata == nullptr) {
    return;
  }
  std::wstring path = std::wstring(appdata) +
                      L"\\com.brian\\tracker\\tracker_quit.log";
  free(appdata);

  FILE* f = nullptr;
  if (_wfopen_s(&f, path.c_str(), L"ab") != 0 || f == nullptr) return;
  SYSTEMTIME t;
  GetLocalTime(&t);
  fprintf(f, "%04d-%02d-%02dT%02d:%02d:%02d.%03d [native] %s\n", t.wYear,
          t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond, t.wMilliseconds,
          msg);
  fflush(f);
  fclose(f);
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  {
    FlutterWindow window(project);
    Win32Window::Point origin(10, 10);
    Win32Window::Size size(1280, 720);
    if (!window.Create(L"tracker", origin, size)) {
      return EXIT_FAILURE;
    }
    window.SetQuitOnClose(true);

    ::MSG msg;
    while (::GetMessage(&msg, nullptr, 0, 0)) {
      ::TranslateMessage(&msg);
      ::DispatchMessage(&msg);
    }
    NativeLog("message loop exited (WM_QUIT received)");
    // Diagnosed via Windows Event Log: tearing down the Flutter engine here
    // crashes inside flutter_windows.dll (0xC0000005), and Windows Error
    // Reporting then keeps the process alive for several seconds. All state
    // is already saved and the tray icon removed by Dart before WM_QUIT, so
    // skip the engine teardown and end the process immediately.
    NativeLog("terminating process without engine teardown");
    ::TerminateProcess(::GetCurrentProcess(), 0);
    // `window` is destroyed at the end of this scope, which shuts down the
    // Flutter engine and the Dart isolate.
  }
  NativeLog("FlutterWindow destroyed (engine shut down)");

  ::CoUninitialize();
  NativeLog("CoUninitialize done; returning from wWinMain");
  return EXIT_SUCCESS;
}
