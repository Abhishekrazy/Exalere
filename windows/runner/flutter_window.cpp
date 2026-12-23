#include "flutter_window.h"

#include <commdlg.h>
#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

std::vector<std::string> PickVideoFiles(HWND owner) {
  std::vector<std::string> result;
  const DWORD kBufferSize = 64 * 1024;
  std::vector<wchar_t> buffer(kBufferSize, L'\0');
  OPENFILENAMEW ofn{};
  ofn.lStructSize = sizeof(ofn);
  ofn.hwndOwner = owner;
  ofn.lpstrFilter =
      L"Video files\0*.mp4;*.mkv;*.avi;*.mov;*.webm;*.m4v;*.wmv;*.flv;*.ts;"
      L"*.m2ts;*.mpg;*.mpeg;*.3gp;*.ogv\0All files\0*.*\0";
  ofn.nFilterIndex = 1;
  ofn.lpstrFile = buffer.data();
  ofn.nMaxFile = kBufferSize;
  ofn.lpstrTitle = L"Open video files";
  ofn.Flags = OFN_ALLOWMULTISELECT | OFN_EXPLORER | OFN_FILEMUSTEXIST |
              OFN_PATHMUSTEXIST | OFN_HIDEREADONLY;
  if (!::GetOpenFileNameW(&ofn)) return result;

  const wchar_t* first = buffer.data();
  const wchar_t* second = first + wcslen(first) + 1;
  if (*second == L'\0') {
    result.push_back(Utf8FromUtf16(first));
    return result;
  }
  std::wstring directory = first;
  if (!directory.empty() && directory.back() != L'\\') directory += L'\\';
  for (const wchar_t* entry = second; *entry != L'\0';
       entry += wcslen(entry) + 1) {
    std::wstring full_path = directory + entry;
    result.push_back(Utf8FromUtf16(full_path.c_str()));
  }
  return result;
}

flutter::EncodableList ListStorageRoots() {
  flutter::EncodableList roots;
  wchar_t drive_buffer[512];
  const DWORD length =
      ::GetLogicalDriveStringsW(512, drive_buffer);
  if (length == 0 || length >= 512) return roots;

  for (const wchar_t* drive = drive_buffer; *drive != L'\0';
       drive += wcslen(drive) + 1) {
    const UINT type = ::GetDriveTypeW(drive);
    if (type != DRIVE_REMOVABLE && type != DRIVE_FIXED &&
        type != DRIVE_REMOTE) {
      continue;
    }
    wchar_t volume_name[MAX_PATH] = L"";
    wchar_t file_system[MAX_PATH] = L"";
    ::GetVolumeInformationW(drive, volume_name, MAX_PATH, nullptr, nullptr,
                            nullptr, file_system, MAX_PATH);

    std::wstring label = volume_name;
    if (label.empty()) {
      label = drive;
      if (!label.empty() && label.back() == L'\\') label.pop_back();
    }
    const UINT ready = ::GetDriveTypeW(drive) != DRIVE_UNKNOWN;
    flutter::EncodableMap entry;
    entry[flutter::EncodableValue("path")] =
        flutter::EncodableValue(Utf8FromUtf16(drive));
    entry[flutter::EncodableValue("label")] =
        flutter::EncodableValue(Utf8FromUtf16(label.c_str()));
    entry[flutter::EncodableValue("removable")] =
        flutter::EncodableValue(type == DRIVE_REMOVABLE);
    entry[flutter::EncodableValue("ready")] =
        flutter::EncodableValue(ready == TRUE);
    roots.push_back(flutter::EncodableValue(entry));
  }
  return roots;
}

constexpr ULONG_PTR kOpenVideoCopyData = 0x4558414C;  // 'EXAL'

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  local_media_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.exalere/local_media",
          &flutter::StandardMethodCodec::GetInstance());
  local_media_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "pickVideos") {
          const auto files = PickVideoFiles(GetHandle());
          flutter::EncodableList entries;
          for (const auto& path : files) {
            flutter::EncodableMap entry;
            entry[flutter::EncodableValue("uri")] =
                flutter::EncodableValue(path);
            entry[flutter::EncodableValue("path")] =
                flutter::EncodableValue(path);
            entry[flutter::EncodableValue("removable")] =
                flutter::EncodableValue(false);
            entries.push_back(flutter::EncodableValue(entry));
          }
          result->Success(flutter::EncodableValue(entries));
        } else if (call.method_name() == "listStorageRoots") {
          result->Success(flutter::EncodableValue(ListStorageRoots()));
        } else if (call.method_name() == "scanVideos") {
          result->Success(flutter::EncodableValue(flutter::EncodableList()));
        } else if (call.method_name() == "readyForOpenPaths") {
          dart_open_ready_ = true;
          result->Success(flutter::EncodableValue(true));
          if (!pending_open_video_.empty()) {
            const std::string path = std::move(pending_open_video_);
            pending_open_video_.clear();
            local_media_channel_->InvokeMethod(
                "openLocalVideo",
                std::make_unique<flutter::EncodableValue>(path));
          }
        } else {
          result->NotImplemented();
        }
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_COPYDATA && flutter_controller_ &&
      local_media_channel_) {
    const auto* copy_data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (copy_data && copy_data->dwData == kOpenVideoCopyData &&
        copy_data->lpData && copy_data->cbData >= sizeof(wchar_t)) {
      std::wstring path(static_cast<const wchar_t*>(copy_data->lpData),
                        copy_data->cbData / sizeof(wchar_t));
      while (!path.empty() && path.back() == L'\0') path.pop_back();
      if (!path.empty()) {
        const std::string utf8_path = Utf8FromUtf16(path.c_str());
        if (dart_open_ready_) {
          local_media_channel_->InvokeMethod(
              "openLocalVideo",
              std::make_unique<flutter::EncodableValue>(utf8_path));
        } else {
          // Dart has not installed its handler yet; deliver after the ready
          // handshake so the handed-off path can never be lost.
          pending_open_video_ = utf8_path;
        }
      }
      return TRUE;
    }
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
