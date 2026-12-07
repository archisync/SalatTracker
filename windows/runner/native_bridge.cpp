#include "native_bridge.h"

#include <commdlg.h>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <mmsystem.h>
#include <shellapi.h>

#include <fstream>
#include <sstream>
#include <string>
#include <vector>

#include "resource.h"

namespace {

constexpr UINT kTrayCallback = WM_APP + 41;
constexpr UINT kTrayId = 1;
constexpr UINT kCmdOpen = 1001;
constexpr UINT kCmdStop = 1002;
constexpr UINT kCmdTest = 1003;
constexpr UINT kCmdQuit = 1004;
constexpr UINT kCmdInfo = 1005;
constexpr wchar_t kRunKey[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kRunValue[] = L"SalatTracker";
constexpr wchar_t kSoundAlias[] = L"salat_tracker_snd";

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif
#ifndef DWMWA_CAPTION_COLOR
#define DWMWA_CAPTION_COLOR 35
#endif

std::wstring Widen(const std::string& s) {
  if (s.empty()) return std::wstring();
  int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
  std::wstring w(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), w.data(), n);
  return w;
}

std::string Narrow(const std::wstring& w) {
  if (w.empty()) return std::string();
  int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), static_cast<int>(w.size()), nullptr, 0, nullptr, nullptr);
  std::string s(n, '\0');
  WideCharToMultiByte(CP_UTF8, 0, w.data(), static_cast<int>(w.size()), s.data(), n, nullptr, nullptr);
  return s;
}

const flutter::EncodableValue* Find(const flutter::EncodableValue* args, const char* key) {
  if (!args) return nullptr;
  const auto* map = std::get_if<flutter::EncodableMap>(args);
  if (!map) return nullptr;
  auto it = map->find(flutter::EncodableValue(key));
  return it == map->end() ? nullptr : &it->second;
}

std::string GetString(const flutter::EncodableValue* args, const char* key) {
  const auto* v = Find(args, key);
  if (v) {
    if (const auto* s = std::get_if<std::string>(v)) return *s;
  }
  return std::string();
}

bool GetBool(const flutter::EncodableValue* args, const char* key, bool fallback = false) {
  const auto* v = Find(args, key);
  if (v) {
    if (const auto* b = std::get_if<bool>(v)) return *b;
  }
  return fallback;
}

int64_t GetInt(const flutter::EncodableValue* args, const char* key, int64_t fallback = 0) {
  const auto* v = Find(args, key);
  if (v) {
    if (const auto* i = std::get_if<int32_t>(v)) return *i;
    if (const auto* l = std::get_if<int64_t>(v)) return *l;
  }
  return fallback;
}

std::wstring ExePath() {
  std::vector<wchar_t> buf(MAX_PATH);
  DWORD len = 0;
  while (true) {
    len = GetModuleFileNameW(nullptr, buf.data(), static_cast<DWORD>(buf.size()));
    if (len < buf.size()) break;
    buf.resize(buf.size() * 2);
  }
  return std::wstring(buf.data(), len);
}

void CopyTruncated(wchar_t* dest, size_t dest_len, const std::wstring& src) {
  wcsncpy_s(dest, dest_len, src.c_str(), _TRUNCATE);
}

}  // namespace

UINT NativeBridge::ShowInstanceMessage() {
  static UINT msg = RegisterWindowMessageW(L"SalatTracker.ShowInstance");
  return msg;
}

NativeBridge::NativeBridge(flutter::BinaryMessenger* messenger, HWND hwnd, bool launched_minimized)
    : hwnd_(hwnd), launched_minimized_(launched_minimized) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "salat_tracker/windows", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) { HandleMethodCall(call, std::move(result)); });
  taskbar_created_msg_ = RegisterWindowMessageW(L"TaskbarCreated");
  AddTray();
}

NativeBridge::~NativeBridge() {
  StopSound();
  RemoveTray();
}

// ---------------------------------------------------------------------------
// Method channel
// ---------------------------------------------------------------------------

void NativeBridge::HandleMethodCall(const flutter::MethodCall<flutter::EncodableValue>& call, Result result) {
  const std::string& m = call.method_name();
  const auto* args = call.arguments();

  if (m == "setLaunchAtStartup") {
    SetLaunchAtStartup(GetBool(args, "enabled"), GetBool(args, "minimized", true));
    result->Success(flutter::EncodableValue(true));
  } else if (m == "isLaunchAtStartup") {
    result->Success(flutter::EncodableValue(IsLaunchAtStartup()));
  } else if (m == "launchedMinimized") {
    result->Success(flutter::EncodableValue(launched_minimized_));
  } else if (m == "setCloseToTray") {
    if (const auto* b = std::get_if<bool>(args)) close_to_tray_ = *b;
    result->Success();
  } else if (m == "show") {
    ShowMainWindow();
    result->Success();
  } else if (m == "bringToFront") {
    bool topmost = false;
    if (const auto* b = std::get_if<bool>(args)) topmost = *b;
    BringToFront(topmost);
    result->Success();
  } else if (m == "setAlwaysOnTop") {
    bool top = false;
    if (const auto* b = std::get_if<bool>(args)) top = *b;
    SetTopmost(top);
    result->Success();
  } else if (m == "playSound") {
    bool ok = PlaySoundFile(Widen(GetString(args, "path")), GetBool(args, "loop"));
    result->Success(flutter::EncodableValue(ok));
  } else if (m == "stopSound") {
    StopSound();
    result->Success();
  } else if (m == "setVolume") {
    // 0..1000, applies to the sound currently opened through MCI.
    int64_t volume = 1000;
    if (const auto* i = std::get_if<int32_t>(args)) volume = *i;
    else if (const auto* l = std::get_if<int64_t>(args)) volume = *l;
    if (volume < 0) volume = 0;
    if (volume > 1000) volume = 1000;
    if (sound_open_) {
      std::wstring cmd = std::wstring(L"setaudio ") + kSoundAlias + L" volume to " + std::to_wstring(volume);
      mciSendStringW(cmd.c_str(), nullptr, 0, nullptr);
    }
    result->Success();
  } else if (m == "notify") {
    Notify(Widen(GetString(args, "title")), Widen(GetString(args, "body")));
    result->Success();
  } else if (m == "setTrayInfo") {
    next_label_ = Widen(GetString(args, "next"));
    ringing_ = GetBool(args, "ringing");
    if (tray_added_) {
      CopyTruncated(nid_.szTip, ARRAYSIZE(nid_.szTip), Widen(GetString(args, "tooltip")));
      nid_.uFlags = NIF_TIP | NIF_SHOWTIP;
      Shell_NotifyIconW(NIM_MODIFY, &nid_);
    }
    result->Success();
  } else if (m == "setTitleBar") {
    SetTitleBar(GetInt(args, "color"), GetBool(args, "dark"));
    result->Success();
  } else if (m == "pickAudio") {
    auto path = PickFile(false, L"Audio files (*.mp3;*.wav;*.wma;*.m4a;*.aac)\0*.mp3;*.wav;*.wma;*.m4a;*.aac\0All files\0*.*\0",
                         nullptr, L"");
    if (path) result->Success(flutter::EncodableValue(Narrow(*path)));
    else result->Success();
  } else if (m == "saveFile") {
    auto path = PickFile(true, L"JSON backup (*.json)\0*.json\0All files\0*.*\0", L"json", Widen(GetString(args, "name")));
    if (!path) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    std::ofstream out(path->c_str(), std::ios::binary | std::ios::trunc);
    const std::string content = GetString(args, "content");
    out.write(content.data(), static_cast<std::streamsize>(content.size()));
    out.close();
    result->Success(flutter::EncodableValue(!out.fail()));
  } else if (m == "openFile") {
    auto path = PickFile(false, L"JSON backup (*.json)\0*.json\0All files\0*.*\0", L"json", L"");
    if (!path) {
      result->Success();
      return;
    }
    std::ifstream in(path->c_str(), std::ios::binary);
    if (!in) {
      result->Error("file_error", "Could not open the selected file.");
      return;
    }
    std::stringstream ss;
    ss << in.rdbuf();
    result->Success(flutter::EncodableValue(ss.str()));
  } else if (m == "openUpdateInstaller") {
    const auto path = Widen(GetString(args, "path"));
    const auto opened = path.size() >= 4 && path.substr(path.size() - 4) == L".exe" &&
        reinterpret_cast<INT_PTR>(ShellExecuteW(hwnd_, L"open", path.c_str(), nullptr,
                                               nullptr, SW_SHOWNORMAL)) > 32;
    result->Success(flutter::EncodableValue(opened));
  } else if (m == "quit") {
    result->Success();
    Quit();
  } else {
    result->NotImplemented();
  }
}

void NativeBridge::SendTrayAction(const char* action) {
  channel_->InvokeMethod("tray", std::make_unique<flutter::EncodableValue>(std::string(action)));
}

// ---------------------------------------------------------------------------
// Window messages
// ---------------------------------------------------------------------------

std::optional<LRESULT> NativeBridge::HandleMessage(HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == ShowInstanceMessage()) {
    ShowMainWindow();
    return 0;
  }
  if (taskbar_created_msg_ != 0 && message == taskbar_created_msg_) {
    tray_added_ = false;
    AddTray();
    return 0;
  }
  switch (message) {
    case WM_CLOSE:
      if (close_to_tray_ && !quitting_ && tray_added_) {
        ShowWindow(hwnd_, SW_HIDE);
        return 0;
      }
      quitting_ = true;
      RemoveTray();
      break;
    case WM_QUERYENDSESSION:
      quitting_ = true;
      break;
    case WM_GETMINMAXINFO: {
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      UINT dpi = GetDpiForWindow(hwnd);
      info->ptMinTrackSize.x = MulDiv(380, dpi, 96);
      info->ptMinTrackSize.y = MulDiv(560, dpi, 96);
      return 0;
    }
    case MM_MCINOTIFY:
      if (wparam == MCI_NOTIFY_SUCCESSFUL && sound_open_ && sound_loop_) {
        std::wstring seek = std::wstring(L"seek ") + kSoundAlias + L" to start";
        mciSendStringW(seek.c_str(), nullptr, 0, nullptr);
        std::wstring play = std::wstring(L"play ") + kSoundAlias + L" notify";
        mciSendStringW(play.c_str(), nullptr, 0, hwnd_);
      }
      return 0;
    case kTrayCallback:
      switch (LOWORD(lparam)) {
        case WM_LBUTTONUP:
        case NIN_SELECT:
        case NIN_KEYSELECT:
        case NIN_BALLOONUSERCLICK:
          ShowMainWindow();
          break;
        case WM_RBUTTONUP:
        case WM_CONTEXTMENU:
          ShowTrayMenu();
          break;
      }
      return 0;
  }
  return std::nullopt;
}

// ---------------------------------------------------------------------------
// Tray
// ---------------------------------------------------------------------------

void NativeBridge::AddTray() {
  if (tray_added_) return;
  nid_ = {};
  nid_.cbSize = sizeof(NOTIFYICONDATAW);
  nid_.hWnd = hwnd_;
  nid_.uID = kTrayId;
  nid_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  nid_.uCallbackMessage = kTrayCallback;
  nid_.hIcon = static_cast<HICON>(LoadImageW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
                                             GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
  CopyTruncated(nid_.szTip, ARRAYSIZE(nid_.szTip), L"Salat Tracker");
  if (Shell_NotifyIconW(NIM_ADD, &nid_)) {
    nid_.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &nid_);
    tray_added_ = true;
  }
}

void NativeBridge::RemoveTray() {
  if (!tray_added_) return;
  Shell_NotifyIconW(NIM_DELETE, &nid_);
  tray_added_ = false;
}

void NativeBridge::ShowTrayMenu() {
  HMENU menu = CreatePopupMenu();
  AppendMenuW(menu, MF_STRING, kCmdOpen, L"Open Salat Tracker");
  if (!next_label_.empty()) AppendMenuW(menu, MF_STRING | MF_GRAYED, kCmdInfo, next_label_.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  if (ringing_) AppendMenuW(menu, MF_STRING, kCmdStop, L"Stop alarm");
  AppendMenuW(menu, MF_STRING, kCmdTest, L"Test alarm");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kCmdQuit, L"Quit");
  SetMenuDefaultItem(menu, kCmdOpen, FALSE);

  POINT pt;
  GetCursorPos(&pt);
  SetForegroundWindow(hwnd_);
  UINT cmd = static_cast<UINT>(TrackPopupMenuEx(menu, TPM_RIGHTBUTTON | TPM_RETURNCMD | TPM_NONOTIFY | TPM_BOTTOMALIGN, pt.x, pt.y, hwnd_,
                              nullptr));
  PostMessageW(hwnd_, WM_NULL, 0, 0);
  DestroyMenu(menu);

  switch (cmd) {
    case kCmdOpen:
      ShowMainWindow();
      break;
    case kCmdStop:
      SendTrayAction("stopAlarm");
      break;
    case kCmdTest:
      SendTrayAction("testAlarm");
      break;
    case kCmdQuit:
      Quit();
      break;
  }
}

void NativeBridge::Quit() {
  quitting_ = true;
  StopSound();
  RemoveTray();
  DestroyWindow(hwnd_);
}

// ---------------------------------------------------------------------------
// Window state
// ---------------------------------------------------------------------------

void NativeBridge::ShowMainWindow() {
  if (IsIconic(hwnd_)) {
    ShowWindow(hwnd_, SW_RESTORE);
  } else {
    ShowWindow(hwnd_, SW_SHOW);
  }
  SetForegroundWindow(hwnd_);
}

void NativeBridge::SetTopmost(bool topmost) {
  SetWindowPos(hwnd_, topmost ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void NativeBridge::BringToFront(bool topmost) {
  ShowMainWindow();
  // Windows restricts focus stealing; attaching to the foreground thread's
  // input queue lets an alarm reliably come to the front.
  HWND fg = GetForegroundWindow();
  DWORD fg_thread = fg ? GetWindowThreadProcessId(fg, nullptr) : 0;
  DWORD me = GetCurrentThreadId();
  if (fg_thread != 0 && fg_thread != me) AttachThreadInput(fg_thread, me, TRUE);
  SetWindowPos(hwnd_, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
  if (!topmost) SetWindowPos(hwnd_, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
  BringWindowToTop(hwnd_);
  SetForegroundWindow(hwnd_);
  if (fg_thread != 0 && fg_thread != me) AttachThreadInput(fg_thread, me, FALSE);
  FLASHWINFO fi{sizeof(FLASHWINFO), hwnd_, FLASHW_ALL | FLASHW_TIMERNOFG, 3, 0};
  FlashWindowEx(&fi);
}

void NativeBridge::SetTitleBar(int64_t argb, bool dark) {
  BOOL use_dark = dark ? TRUE : FALSE;
  DwmSetWindowAttribute(hwnd_, DWMWA_USE_IMMERSIVE_DARK_MODE, &use_dark, sizeof(use_dark));
  // Caption colour is Windows 11 only; on Windows 10 this call simply fails.
  COLORREF color = RGB((argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF);
  DwmSetWindowAttribute(hwnd_, DWMWA_CAPTION_COLOR, &color, sizeof(color));
}

// ---------------------------------------------------------------------------
// Sound (MCI handles WAV/MP3/WMA; looping via MM_MCINOTIFY)
// ---------------------------------------------------------------------------

bool NativeBridge::PlaySoundFile(const std::wstring& path, bool loop) {
  StopSound();
  if (path.empty()) return false;
  if (path == L"system") {
    return PlaySoundW(L"SystemNotification", nullptr, SND_ALIAS | SND_ASYNC | SND_NODEFAULT) != FALSE;
  }
  std::wstring open = L"open \"" + path + L"\" type mpegvideo alias " + kSoundAlias;
  if (mciSendStringW(open.c_str(), nullptr, 0, nullptr) == 0) {
    sound_open_ = true;
    sound_loop_ = loop;
    std::wstring play = std::wstring(L"play ") + kSoundAlias + L" notify";
    if (mciSendStringW(play.c_str(), nullptr, 0, hwnd_) == 0) return true;
    StopSound();
  }
  // Fallback for plain WAV files.
  DWORD flags = SND_FILENAME | SND_ASYNC | SND_NODEFAULT | (loop ? SND_LOOP : 0);
  return PlaySoundW(path.c_str(), nullptr, flags) != FALSE;
}

void NativeBridge::StopSound() {
  if (sound_open_) {
    std::wstring stop = std::wstring(L"stop ") + kSoundAlias;
    mciSendStringW(stop.c_str(), nullptr, 0, nullptr);
    std::wstring close = std::wstring(L"close ") + kSoundAlias;
    mciSendStringW(close.c_str(), nullptr, 0, nullptr);
    sound_open_ = false;
  }
  sound_loop_ = false;
  PlaySoundW(nullptr, nullptr, 0);
}

// ---------------------------------------------------------------------------
// Notifications (tray balloon = native toast on Windows 10/11)
// ---------------------------------------------------------------------------

void NativeBridge::Notify(const std::wstring& title, const std::wstring& body) {
  if (!tray_added_) AddTray();
  if (!tray_added_) return;
  NOTIFYICONDATAW n = nid_;
  n.uFlags = NIF_INFO;
  CopyTruncated(n.szInfoTitle, ARRAYSIZE(n.szInfoTitle), title);
  CopyTruncated(n.szInfo, ARRAYSIZE(n.szInfo), body.empty() ? L" " : body);
  n.dwInfoFlags = NIIF_USER | NIIF_LARGE_ICON | NIIF_NOSOUND;
  n.hBalloonIcon = static_cast<HICON>(LoadImageW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
                                                 GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), LR_DEFAULTCOLOR));
  Shell_NotifyIconW(NIM_MODIFY, &n);
}

// ---------------------------------------------------------------------------
// Start with Windows (per-user Run key)
// ---------------------------------------------------------------------------

void NativeBridge::SetLaunchAtStartup(bool enabled, bool minimized) {
  HKEY key;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, kRunKey, 0, KEY_SET_VALUE, &key) != ERROR_SUCCESS) return;
  if (enabled) {
    std::wstring cmd = L"\"" + ExePath() + L"\"" + (minimized ? L" --minimized" : L"");
    RegSetValueExW(key, kRunValue, 0, REG_SZ, reinterpret_cast<const BYTE*>(cmd.c_str()),
                   static_cast<DWORD>((cmd.size() + 1) * sizeof(wchar_t)));
  } else {
    RegDeleteValueW(key, kRunValue);
  }
  RegCloseKey(key);
}

bool NativeBridge::IsLaunchAtStartup() {
  HKEY key;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, kRunKey, 0, KEY_QUERY_VALUE, &key) != ERROR_SUCCESS) return false;
  bool exists = RegQueryValueExW(key, kRunValue, nullptr, nullptr, nullptr, nullptr) == ERROR_SUCCESS;
  RegCloseKey(key);
  return exists;
}

// ---------------------------------------------------------------------------
// File dialogs
// ---------------------------------------------------------------------------

std::optional<std::wstring> NativeBridge::PickFile(bool save, const wchar_t* filter, const wchar_t* def_ext,
                                                   const std::wstring& default_name) {
  std::vector<wchar_t> buffer(32768, L'\0');
  if (!default_name.empty()) wcsncpy_s(buffer.data(), buffer.size(), default_name.c_str(), _TRUNCATE);
  OPENFILENAMEW ofn{};
  ofn.lStructSize = sizeof(ofn);
  ofn.hwndOwner = hwnd_;
  ofn.lpstrFilter = filter;
  ofn.lpstrFile = buffer.data();
  ofn.nMaxFile = static_cast<DWORD>(buffer.size());
  ofn.lpstrDefExt = def_ext;
  ofn.Flags = OFN_NOCHANGEDIR | OFN_PATHMUSTEXIST | OFN_EXPLORER;
  BOOL ok;
  if (save) {
    ofn.Flags |= OFN_OVERWRITEPROMPT;
    ok = GetSaveFileNameW(&ofn);
  } else {
    ofn.Flags |= OFN_FILEMUSTEXIST;
    ok = GetOpenFileNameW(&ofn);
  }
  if (!ok) return std::nullopt;
  return std::wstring(buffer.data());
}
