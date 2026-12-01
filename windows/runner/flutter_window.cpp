#include "flutter_window.h"

#include <dwmapi.h>
#include <dxgi.h>
#include <flutter/standard_method_codec.h>
#include <wrl/client.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

flutter::EncodableValue ReadDisplay(HWND window, flutter::FlutterEngine* engine) {
  using flutter::EncodableMap;
  using flutter::EncodableValue;
  EncodableMap info;

  MONITORINFOEXW monitor = {};
  monitor.cbSize = sizeof(monitor);
  HMONITOR output = MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
  if (GetMonitorInfoW(output, &monitor)) {
    DEVMODEW mode = {};
    mode.dmSize = sizeof(mode);
    if (EnumDisplaySettingsW(monitor.szDevice, ENUM_CURRENT_SETTINGS, &mode) &&
        mode.dmDisplayFrequency > 1) {
      info[EncodableValue("displayHz")] =
          EncodableValue(static_cast<double>(mode.dmDisplayFrequency));
    }
  }

  DWM_TIMING_INFO timing = {};
  timing.cbSize = sizeof(timing);
  if (SUCCEEDED(DwmGetCompositionTimingInfo(nullptr, &timing)) &&
      timing.rateRefresh.uiDenominator != 0 &&
      timing.rateRefresh.uiNumerator != 0) {
    info[EncodableValue("compositorHz")] = EncodableValue(
        static_cast<double>(timing.rateRefresh.uiNumerator) /
        timing.rateRefresh.uiDenominator);
  }

  Microsoft::WRL::ComPtr<IDXGIAdapter> adapter;
  DXGI_ADAPTER_DESC description = {};
  if (engine->GetGraphicsAdapter(adapter.GetAddressOf()) && adapter &&
      SUCCEEDED(adapter->GetDesc(&description))) {
    info[EncodableValue("gpu")] =
        EncodableValue(Utf8FromUtf16(description.Description));
  }
  return EncodableValue(std::move(info));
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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  auto* engine = flutter_controller_->engine();
  display_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          engine->messenger(), "riftborn/display",
          &flutter::StandardMethodCodec::GetInstance());
  display_channel_->SetMethodCallHandler([this, engine](
      const auto& call, auto result) {
    if (call.method_name() == "read") {
      result->Success(ReadDisplay(GetHandle(), engine));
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
  if (display_channel_) {
    display_channel_->SetMethodCallHandler(nullptr);
    display_channel_.reset();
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

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
