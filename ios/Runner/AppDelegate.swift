import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  // 앱 설정 열기 채널 (lib/core/permission/app_settings_opener.dart 와 같은 이름)
  private static let appSettingsChannelName = "kr.suhsaechan.ballpen_shot/app_settings"
  private static let openAppSettingsMethod = "openAppSettings"
  // 앱 밖 분석 채널 (#152, 엔진과 함께 유지)
  private var analysisContinuationChannel: AnalysisContinuationChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // 암시적 엔진 초기화 시점에 플러그인 등록 (UIScene 방식)
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerAppSettingsChannel(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AnalysisContinuationChannel") {
      analysisContinuationChannel = AnalysisContinuationChannel(messenger: registrar.messenger())
    }
  }

  // 설정 앱의 이 앱 화면 열기 (사진 권한 항목이 있는 곳)
  private func registerAppSettingsChannel(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "AppSettingsChannel") else { return }
    let channel = FlutterMethodChannel(
      name: AppDelegate.appSettingsChannelName,
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == AppDelegate.openAppSettingsMethod,
        let settingsUrl = URL(string: UIApplication.openSettingsURLString)
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      UIApplication.shared.open(settingsUrl) { _ in result(nil) }
    }
  }
}
