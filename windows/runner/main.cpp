#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <shellapi.h>

#include <cwctype>
#include <string>
#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr ULONG_PTR kOpenVideoCopyData = 0x4558414C;  // 'EXAL'

bool HasVideoExtension(const std::wstring& path) {
  const auto dot = path.find_last_of(L'.');
  if (dot == std::wstring::npos) return false;
  std::wstring extension = path.substr(dot + 1);
  for (auto& ch : extension) ch = static_cast<wchar_t>(::towlower(ch));
  static const wchar_t* kExtensions[] = {
      L"mp4",  L"mkv", L"avi",  L"mov", L"webm", L"m4v", L"wmv",
      L"flv",  L"ts",  L"m2ts", L"mpg", L"mpeg", L"3gp", L"ogv",
  };
  for (const auto* candidate : kExtensions) {
    if (extension == candidate) return true;
  }
  return false;
}

bool FindVideoArgument(std::wstring* out) {
  int argc = 0;
  LPWSTR* argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (!argv) return false;
  bool found = false;
  for (int i = 1; i < argc; ++i) {
    std::wstring argument = argv[i];
    if (argument.size() >= 2 && argument.front() == L'"' &&
        argument.back() == L'"') {
      argument = argument.substr(1, argument.size() - 2);
    }
    if (!HasVideoExtension(argument)) continue;
    if (::GetFileAttributesW(argument.c_str()) == INVALID_FILE_ATTRIBUTES) {
      continue;
    }
    wchar_t full_path[MAX_PATH];
    if (::GetFullPathNameW(argument.c_str(), MAX_PATH, full_path, nullptr) >
        0) {
      *out = full_path;
      found = true;
      break;
    }
  }
  ::LocalFree(argv);
  return found;
}

}  // namespace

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

  // Single instance: a second launch (for example double-clicking another
  // video in Explorer) hands its path to the running player instead of
  // spawning a second app.
  HANDLE single_instance =
      ::CreateMutexW(nullptr, FALSE, L"Local\\Exalere_SingleInstance_v1");
  if (single_instance && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    std::wstring video_path;
    const bool has_video = FindVideoArgument(&video_path);
    HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Exalere");
    if (existing) {
      if (has_video) {
        COPYDATASTRUCT copy_data{};
        copy_data.dwData = kOpenVideoCopyData;
        copy_data.cbData = static_cast<DWORD>(
            (video_path.size() + 1) * sizeof(wchar_t));
        copy_data.lpData = const_cast<wchar_t*>(video_path.c_str());
        ::SendMessageW(existing, WM_COPYDATA, 0,
                       reinterpret_cast<LPARAM>(&copy_data));
      }
      ::ShowWindow(existing, SW_RESTORE);
      ::SetForegroundWindow(existing);
    }
    ::CoUninitialize();
    return EXIT_SUCCESS;
  }

  // Initialize and protect libmpv-2.dll against libxml2 cleanup crashes on Windows 11.
  // 1. Initialize static critical sections (xmlMemMutex at 0x2082a60, xmlInitMutex at 0x2082d00, xmlDictMutex at 0x2082d60).
  // 2. Patch xmlCleanupParser (0xa2f7d0) and xmlDictCleanup (0xa48920) with 'ret' (0xc3) to prevent dash_close
  //    from destroying xmlDictMutex when switching servers or closing streams.
  // 3. NOP out the 5-byte call to xmlCleanupParser in dash_close (0x9a5f69).
  wchar_t exePath[MAX_PATH];
  if (::GetModuleFileNameW(nullptr, exePath, MAX_PATH) > 0) {
    wchar_t* lastSlash = wcsrchr(exePath, L'\\');
    if (lastSlash) {
      *lastSlash = L'\0';
      ::SetDllDirectoryW(exePath);
      std::wstring mpvPath = std::wstring(exePath) + L"\\libmpv-2.dll";
      HMODULE hMpv = ::LoadLibraryW(mpvPath.c_str());
      if (!hMpv) {
        hMpv = ::LoadLibraryW(L"libmpv-2.dll");
      }
      if (hMpv) {
        uintptr_t base = reinterpret_cast<uintptr_t>(hMpv);

        // 1. Initialize static critical sections
        const uintptr_t csOffsets[] = {0x2082a60, 0x2082d00, 0x2082d60};
        for (uintptr_t off : csOffsets) {
          auto pCs = reinterpret_cast<CRITICAL_SECTION*>(base + off);
          ::InitializeCriticalSection(pCs);
        }

        // 2. Patch xmlCleanupParser and xmlDictCleanup with 'ret' (0xc3)
        const uintptr_t patchOffsets[] = {0xa2f7d0, 0xa48920};
        for (uintptr_t off : patchOffsets) {
          void* addr = reinterpret_cast<void*>(base + off);
          DWORD oldProtect = 0;
          if (::VirtualProtect(addr, 1, PAGE_EXECUTE_READWRITE, &oldProtect)) {
            *reinterpret_cast<uint8_t*>(addr) = 0xc3; // ret
            ::VirtualProtect(addr, 1, oldProtect, &oldProtect);
          }
        }

        // 3. NOP out the call to xmlCleanupParser in dash_close (0x9a5f69, 5 bytes)
        void* dashCallAddr = reinterpret_cast<void*>(base + 0x9a5f69);
        DWORD oldProtect = 0;
        if (::VirtualProtect(dashCallAddr, 5, PAGE_EXECUTE_READWRITE, &oldProtect)) {
          memset(dashCallAddr, 0x90, 5); // NOP x5
          ::VirtualProtect(dashCallAddr, 5, oldProtect, &oldProtect);
        }
      }
    }
  }

  flutter::DartProject project(L"data");

  // Do not call project.set_impeller_switch(...) here: the Windows embedder in
  // the pinned Flutter SDK (3.41.6) does not expose flutter::ImpellerSwitch --
  // its dart_project.h only declares GpuPreference and UIThreadPolicy, so that
  // API is not available and the runner fails to compile with C2039.
  // The renderer is therefore left at the engine default. If Impeller must be
  // forced off at runtime, launch the exe with the engine switch environment
  // variables instead (supported by the Windows embedder):
  //   FLUTTER_ENGINE_SWITCHES=1
  //   FLUTTER_ENGINE_SWITCH_1=enable-impeller=false

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Exalere", origin, size)) {
    return EXIT_FAILURE;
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
