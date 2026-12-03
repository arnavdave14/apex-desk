#include "flutter_window.h"

#include <winhttp.h>

#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"

namespace {

HHOOK g_keyboard_hook = nullptr;

std::wstring Utf8ToWide(const std::string& str) {
  if (str.empty()) return std::wstring();
  int len = MultiByteToWideChar(CP_UTF8, 0, str.c_str(),
                                static_cast<int>(str.size()), nullptr, 0);
  if (len <= 0) return std::wstring();
  std::wstring result(len, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, str.c_str(), static_cast<int>(str.size()),
                      &result[0], len);
  return result;
}

LRESULT CALLBACK LowLevelKeyboardProc(int nCode, WPARAM wParam,
                                      LPARAM lParam) {
  if (nCode == HC_ACTION) {
    const auto* kbd = reinterpret_cast<KBDLLHOOKSTRUCT*>(lParam);
    const bool alt_down = (kbd->flags & LLKHF_ALTDOWN) != 0;
    const bool ctrl_down = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;

    // Block OS task-switching / shell shortcuts while the Time-In gate is active.
    if (kbd->vkCode == VK_LWIN || kbd->vkCode == VK_RWIN ||
        kbd->vkCode == VK_APPS ||
        (kbd->vkCode == VK_TAB && alt_down) ||
        (kbd->vkCode == VK_ESCAPE && (alt_down || ctrl_down)) ||
        (kbd->vkCode == VK_F4 && alt_down)) {
      return 1;
    }
  }
  return CallNextHookEx(nullptr, nCode, wParam, lParam);
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() { SetKioskLock(false); }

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
  SetupWindowGuardChannel();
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

void FlutterWindow::OnDestroy() {
  SetKioskLock(false);
  guard_channel_.reset();

  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::SetupWindowGuardChannel() {
  guard_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "apex_desk/window_guard",
          &flutter::StandardMethodCodec::GetInstance());

  guard_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setKioskLock") {
          bool locked = false;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("locked"));
            if (it != args->end()) {
              if (const auto* val = std::get_if<bool>(&it->second)) {
                locked = *val;
              }
            }
          }
          SetKioskLock(locked);
          result->Success(flutter::EncodableValue(true));
        } else if (call.method_name() == "setShutdownConfig") {
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto base_it = args->find(flutter::EncodableValue("baseUrl"));
            if (base_it != args->end()) {
              if (const auto* s = std::get_if<std::string>(&base_it->second)) {
                base_url_ = *s;
              }
            }
            auto tok_it = args->find(flutter::EncodableValue("token"));
            if (tok_it != args->end()) {
              if (const auto* s = std::get_if<std::string>(&tok_it->second)) {
                jwt_token_ = *s;
              }
            }
            auto auto_it =
                args->find(flutter::EncodableValue("shouldAutoClockOut"));
            if (auto_it != args->end()) {
              if (const auto* b = std::get_if<bool>(&auto_it->second)) {
                should_auto_clock_out_ = *b;
                if (should_auto_clock_out_) {
                  punch_out_sent_ = false;
                }
              }
            }
          }
          result->Success(flutter::EncodableValue(true));
        } else {
          result->NotImplemented();
        }
      });
}

void FlutterWindow::SetKioskLock(bool locked) {
  if (locked) {
    if (!g_keyboard_hook) {
      g_keyboard_hook = SetWindowsHookExW(
          WH_KEYBOARD_LL, LowLevelKeyboardProc, GetModuleHandleW(nullptr), 0);
    }
  } else {
    if (g_keyboard_hook) {
      UnhookWindowsHookEx(g_keyboard_hook);
      g_keyboard_hook = nullptr;
    }
  }
}

bool FlutterWindow::PerformAutoPunchOut() {
  if (base_url_.empty() || jwt_token_.empty()) {
    return false;
  }

  std::string full_url = base_url_;
  while (!full_url.empty() && full_url.back() == '/') {
    full_url.pop_back();
  }
  full_url += "/attendance/punch-out";

  std::wstring wurl = Utf8ToWide(full_url);
  if (wurl.empty()) return false;

  URL_COMPONENTS url_comp{};
  url_comp.dwStructSize = sizeof(url_comp);
  wchar_t host[256] = {};
  wchar_t path[512] = {};
  url_comp.lpszHostName = host;
  url_comp.dwHostNameLength = _countof(host);
  url_comp.lpszUrlPath = path;
  url_comp.dwUrlPathLength = _countof(path);

  if (!WinHttpCrackUrl(wurl.c_str(), static_cast<DWORD>(wurl.length()), 0,
                       &url_comp)) {
    return false;
  }

  HINTERNET hSession =
      WinHttpOpen(L"ApexDesk/1.0", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY,
                  WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
  if (!hSession) return false;

  WinHttpSetTimeouts(hSession, 1500, 1500, 2000, 2000);

  HINTERNET hConnect = WinHttpConnect(hSession, host, url_comp.nPort, 0);
  if (!hConnect) {
    WinHttpCloseHandle(hSession);
    return false;
  }

  DWORD flags =
      (url_comp.nScheme == INTERNET_SCHEME_HTTPS) ? WINHTTP_FLAG_SECURE : 0;
  HINTERNET hRequest = WinHttpOpenRequest(
      hConnect, L"POST", path, nullptr, WINHTTP_NO_REFERER,
      WINHTTP_DEFAULT_ACCEPT_TYPES, flags);
  if (!hRequest) {
    WinHttpCloseHandle(hConnect);
    WinHttpCloseHandle(hSession);
    return false;
  }

  std::wstring headers = L"Content-Type: application/json\r\nAuthorization: Bearer " +
                         Utf8ToWide(jwt_token_) + L"\r\n";
  const char* body = "{\"work_summary\":\"Auto time-out on PC shutdown\"}";
  const DWORD body_len = static_cast<DWORD>(strlen(body));

  BOOL sent = WinHttpSendRequest(
      hRequest, headers.c_str(), static_cast<DWORD>(headers.length()),
      const_cast<char*>(body), body_len, body_len, 0);
  bool ok = false;
  if (sent && WinHttpReceiveResponse(hRequest, nullptr)) {
    DWORD status_code = 0;
    DWORD size = sizeof(status_code);
    if (WinHttpQueryHeaders(
            hRequest, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
            WINHTTP_HEADER_NAME_BY_INDEX, &status_code, &size,
            WINHTTP_NO_HEADER_INDEX)) {
      ok = (status_code >= 200 && status_code < 300);
    }
  }

  WinHttpCloseHandle(hRequest);
  WinHttpCloseHandle(hConnect);
  WinHttpCloseHandle(hSession);
  return ok;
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

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_QUERYENDSESSION:
      if (should_auto_clock_out_ && !punch_out_sent_) {
        ShutdownBlockReasonCreate(
            hwnd, L"Recording automatic Time Out before PC shutdown...");
        ShowWindow(hwnd, SW_RESTORE);
        SetForegroundWindow(hwnd);
        if (guard_channel_) {
          guard_channel_->InvokeMethod("onSystemShutdown", nullptr);
        }
        PerformAutoPunchOut();
        punch_out_sent_ = true;
        ShutdownBlockReasonDestroy(hwnd);
      }
      return TRUE;
    case WM_ENDSESSION:
      if (wparam == TRUE) {
        if (should_auto_clock_out_ && !punch_out_sent_) {
          PerformAutoPunchOut();
          punch_out_sent_ = true;
        }
        SetKioskLock(false);
      }
      return 0;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
