#ifndef RUNNER_NATIVE_BRIDGE_H_
#define RUNNER_NATIVE_BRIDGE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <shellapi.h>

#include <memory>
#include <optional>
#include <string>

// Native Windows services exposed to Dart over the "salat_tracker/windows"
// method channel: system tray, start-with-Windows, alarm sound playback,
// toast-style balloon notifications, foreground/topmost handling, file
// dialogs and title-bar theming. Works on Windows 10 (1809+) and Windows 11.
class NativeBridge {
 public:
  NativeBridge(flutter::BinaryMessenger* messenger, HWND hwnd, bool launched_minimized);
  ~NativeBridge();

  // Lets the bridge handle top-level window messages. Returns a value when
  // the message was fully handled.
  std::optional<LRESULT> HandleMessage(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam);

  // Message posted by a second instance to ask the first one to show itself.
  static UINT ShowInstanceMessage();

  void ShowMainWindow();

 private:
  using Result = std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>;
  void HandleMethodCall(const flutter::MethodCall<flutter::EncodableValue>& call, Result result);

  void AddTray();
  void RemoveTray();
  void ShowTrayMenu();
  void SendTrayAction(const char* action);
  void BringToFront(bool topmost);
  void SetTopmost(bool topmost);
  bool PlaySoundFile(const std::wstring& path, bool loop);
  void StopSound();
  void Notify(const std::wstring& title, const std::wstring& body);
  void SetLaunchAtStartup(bool enabled, bool minimized);
  bool IsLaunchAtStartup();
  void SetTitleBar(int64_t argb, bool dark);
  std::optional<std::wstring> PickFile(bool save, const wchar_t* filter, const wchar_t* def_ext,
                                       const std::wstring& default_name);
  void Quit();

  HWND hwnd_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  NOTIFYICONDATAW nid_{};
  bool tray_added_ = false;
  bool close_to_tray_ = true;
  bool quitting_ = false;
  bool launched_minimized_ = false;
  bool ringing_ = false;
  bool sound_open_ = false;
  bool sound_loop_ = false;
  std::wstring next_label_;
  UINT taskbar_created_msg_ = 0;
};

#endif  // RUNNER_NATIVE_BRIDGE_H_
