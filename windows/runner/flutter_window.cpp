#include "flutter_window.h"

#include <dwmapi.h>
#include <shellapi.h>
#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif
#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif
#ifndef DWMWCP_ROUND
#define DWMWCP_ROUND 2
#endif
#ifndef DWMWA_SYSTEMBACKDROP_TYPE
#define DWMWA_SYSTEMBACKDROP_TYPE 38
#endif
#ifndef DWMSBT_NONE
#define DWMSBT_NONE 1
#endif
#ifndef DWMSBT_TRANSIENTWINDOW
#define DWMSBT_TRANSIENTWINDOW 3
#endif

namespace {

enum ACCENT_STATE {
  ACCENT_DISABLED = 0,
  ACCENT_ENABLE_ACRYLICBLURBEHIND = 4,
};

struct ACCENT_POLICY {
  int AccentState;
  int AccentFlags;
  int GradientColor;
  int AnimationId;
};

struct WINDOWCOMPOSITIONATTRIBDATA {
  int Attrib;
  PVOID pvData;
  SIZE_T cbData;
};

constexpr int kWcaAccentPolicy = 19;
constexpr UINT kTrayIconMsg = WM_APP + 101;
constexpr UINT kTrayIconId = 1;
constexpr UINT_PTR kTrayMenuShow = 1001;
constexpr UINT_PTR kTrayMenuTogglePlay = 1002;
constexpr UINT_PTR kTrayMenuNext = 1003;
constexpr UINT_PTR kTrayMenuExit = 1004;

bool TrySetAcrylicFallback(HWND hwnd, bool enabled, bool is_dark) {
  HMODULE user32 = GetModuleHandleA("user32.dll");
  if (!user32) {
    return false;
  }
  using SetWindowCompositionAttributeFn =
      BOOL(WINAPI*)(HWND, WINDOWCOMPOSITIONATTRIBDATA*);
  auto set_wca = reinterpret_cast<SetWindowCompositionAttributeFn>(
      GetProcAddress(user32, "SetWindowCompositionAttribute"));
  if (!set_wca) {
    return false;
  }
  ACCENT_POLICY policy{};
  policy.AccentState =
      enabled ? ACCENT_ENABLE_ACRYLICBLURBEHIND : ACCENT_DISABLED;
  policy.AccentFlags = 0;
  // Low-opacity ABGR tint so the underlying windows remain clearly visible.
  policy.GradientColor = enabled ? (is_dark ? 0x33121418 : 0x44F6F8FC) : 0;
  policy.AnimationId = 0;

  WINDOWCOMPOSITIONATTRIBDATA data{kWcaAccentPolicy, &policy, sizeof(policy)};
  return set_wca(hwnd, &data) != FALSE;
}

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
  SetupWindowChannel();
  taskbar_created_msg_ = RegisterWindowMessageW(L"TaskbarCreated");
  InitTrayIcon();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::SetupWindowChannel() {
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.liquidplayer.liquid_player/window",
          &flutter::StandardMethodCodec::GetInstance());

  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const HWND hwnd = GetHandle();
        if (hwnd == nullptr) {
          result->Success();
          return;
        }
        const std::string& method = call.method_name();
        if (method == "startDragging") {
          ReleaseCapture();
          SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
          result->Success();
        } else if (method == "minimize") {
          ShowWindow(hwnd, SW_MINIMIZE);
          result->Success();
        } else if (method == "toggleMaximize") {
          if (IsZoomed(hwnd)) {
            ShowWindow(hwnd, SW_RESTORE);
          } else {
            ShowWindow(hwnd, SW_MAXIMIZE);
          }
          result->Success(flutter::EncodableValue(IsZoomed(hwnd) != FALSE));
        } else if (method == "isMaximized") {
          result->Success(flutter::EncodableValue(IsZoomed(hwnd) != FALSE));
        } else if (method == "setAlwaysOnTop") {
          bool on_top = false;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("value"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                on_top = *val;
              }
            }
          }
          SetWindowPos(hwnd, on_top ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
                       SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
          result->Success(flutter::EncodableValue(on_top));
        } else if (method == "setTheme") {
          BOOL dark = FALSE;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("isDark"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                dark = *val ? TRUE : FALSE;
              }
            }
          }
          DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, &dark,
                                sizeof(dark));
          result->Success();
        } else if (method == "setWindowBackdrop") {
          bool enabled = false;
          bool is_dark = false;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto enabled_it = args->find(flutter::EncodableValue("enabled"));
            if (enabled_it != args->end()) {
              if (const auto* val = std::get_if<bool>(&enabled_it->second)) {
                enabled = *val;
              }
            }
            auto dark_it = args->find(flutter::EncodableValue("isDark"));
            if (dark_it != args->end()) {
              if (const auto* val = std::get_if<bool>(&dark_it->second)) {
                is_dark = *val;
              }
            }
          }

          BOOL dark_attr = is_dark ? TRUE : FALSE;
          DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE,
                                &dark_attr, sizeof(dark_attr));

          if (enabled) {
            const MARGINS glass_margins = {-1, -1, -1, -1};
            DwmExtendFrameIntoClientArea(hwnd, &glass_margins);
            const int corner_pref = DWMWCP_ROUND;
            DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE,
                                  &corner_pref, sizeof(corner_pref));
            int backdrop = DWMSBT_TRANSIENTWINDOW;
            HRESULT hr = DwmSetWindowAttribute(
                hwnd, DWMWA_SYSTEMBACKDROP_TYPE, &backdrop, sizeof(backdrop));
            if (FAILED(hr)) {
              TrySetAcrylicFallback(hwnd, true, is_dark);
            }
          } else {
            int backdrop = DWMSBT_NONE;
            HRESULT hr = DwmSetWindowAttribute(
                hwnd, DWMWA_SYSTEMBACKDROP_TYPE, &backdrop, sizeof(backdrop));
            if (FAILED(hr)) {
              TrySetAcrylicFallback(hwnd, false, is_dark);
            }
            const MARGINS caption_margins = {0, 0, 1, 0};
            DwmExtendFrameIntoClientArea(hwnd, &caption_margins);
            const int corner_pref = DWMWCP_ROUND;
            DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE,
                                  &corner_pref, sizeof(corner_pref));
          }

          SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                       SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE |
                           SWP_NOZORDER | SWP_NOACTIVATE);
          result->Success();
        } else if (method == "close") {
          if (minimize_to_tray_on_close_) {
            HideToTray();
          } else {
            force_exit_ = true;
            PostMessage(hwnd, WM_CLOSE, 0, 0);
          }
          result->Success();
        } else if (method == "exitApp") {
          force_exit_ = true;
          PostMessage(hwnd, WM_CLOSE, 0, 0);
          result->Success();
        } else if (method == "hideToTray") {
          HideToTray();
          result->Success();
        } else if (method == "setMinimizeToTrayOnClose") {
          bool value = true;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("value"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                value = *val;
              }
            }
          }
          minimize_to_tray_on_close_ = value;
          result->Success(
              flutter::EncodableValue(minimize_to_tray_on_close_));
        } else {
          result->NotImplemented();
        }
      });
}

void FlutterWindow::InitTrayIcon() {
  const HWND hwnd = GetHandle();
  if (hwnd == nullptr || tray_icon_added_) {
    return;
  }

  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = hwnd;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  nid.uCallbackMessage = kTrayIconMsg;

  HICON icon = static_cast<HICON>(LoadImageW(
      GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON),
      LR_DEFAULTCOLOR | LR_SHARED));
  if (icon == nullptr) {
    icon = LoadIconW(GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  }
  nid.hIcon = icon;
  wcsncpy_s(nid.szTip, L"Liquid Player", _TRUNCATE);

  if (Shell_NotifyIconW(NIM_ADD, &nid) != FALSE) {
    tray_icon_added_ = true;
  }
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_icon_added_) {
    return;
  }
  const HWND hwnd = GetHandle();
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = hwnd;
  nid.uID = kTrayIconId;
  Shell_NotifyIconW(NIM_DELETE, &nid);
  tray_icon_added_ = false;
}

void FlutterWindow::HideToTray() {
  const HWND hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  if (!tray_icon_added_) {
    InitTrayIcon();
  }
  ShowWindow(hwnd, SW_HIDE);
}

void FlutterWindow::RestoreFromTray() {
  const HWND hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  ShowWindow(hwnd, IsIconic(hwnd) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(hwnd);
}

void FlutterWindow::InvokeTrayAction(const char* action) {
  if (!window_channel_) {
    return;
  }
  window_channel_->InvokeMethod(
      "trayAction",
      std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
          {flutter::EncodableValue("action"),
           flutter::EncodableValue(std::string(action))},
      }));
}

void FlutterWindow::ShowTrayContextMenu() {
  const HWND hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  HMENU menu = CreatePopupMenu();
  if (menu == nullptr) {
    return;
  }
  AppendMenuW(menu, MF_STRING, kTrayMenuShow, L"\u663E\u793A\u4E3B\u7A97\u53E3");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kTrayMenuTogglePlay,
              L"\u64AD\u653E / \u6682\u505C");
  AppendMenuW(menu, MF_STRING, kTrayMenuNext, L"\u4E0B\u4E00\u9996");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kTrayMenuExit, L"\u9000\u51FA Liquid Player");

  POINT pt{};
  GetCursorPos(&pt);
  SetForegroundWindow(hwnd);
  TrackPopupMenu(menu, TPM_RIGHTBUTTON, pt.x, pt.y, 0, hwnd, nullptr);
  PostMessage(hwnd, WM_NULL, 0, 0);
  DestroyMenu(menu);
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  if (window_channel_) {
    window_channel_->SetMethodCallHandler(nullptr);
    window_channel_ = nullptr;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  if (taskbar_created_msg_ != 0 && message == taskbar_created_msg_) {
    tray_icon_added_ = false;
    InitTrayIcon();
    return 0;
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_CLOSE:
      if (minimize_to_tray_on_close_ && !force_exit_) {
        HideToTray();
        return 0;
      }
      break;
    case kTrayIconMsg: {
      const UINT tray_event = LOWORD(lparam);
      if (tray_event == WM_LBUTTONUP || tray_event == WM_LBUTTONDBLCLK) {
        RestoreFromTray();
        return 0;
      }
      if (tray_event == WM_RBUTTONUP || tray_event == WM_CONTEXTMENU) {
        ShowTrayContextMenu();
        return 0;
      }
      break;
    }
    case WM_COMMAND: {
      const UINT_PTR cmd = LOWORD(wparam);
      if (cmd == kTrayMenuShow) {
        RestoreFromTray();
        return 0;
      }
      if (cmd == kTrayMenuTogglePlay) {
        InvokeTrayAction("togglePlay");
        return 0;
      }
      if (cmd == kTrayMenuNext) {
        InvokeTrayAction("nextTrack");
        return 0;
      }
      if (cmd == kTrayMenuExit) {
        if (window_channel_) {
          InvokeTrayAction("quit");
        } else {
          force_exit_ = true;
          PostMessage(hwnd, WM_CLOSE, 0, 0);
        }
        return 0;
      }
      break;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
