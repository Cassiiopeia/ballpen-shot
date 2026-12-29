import AVFoundation
import Flutter
import StoreKit
import UIKit
import os

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  // 앱 설정 열기 채널 (lib/core/permission/app_settings_opener.dart 와 같은 이름)
  private static let appSettingsChannelName = "kr.suhsaechan.ballpen_shot/app_settings"
  private static let openAppSettingsMethod = "openAppSettings"
  // 기기 상태 읽기 채널 (#184 현장 디버깅, lib/core/config/native_channel_names.dart 와 같은 이름)
  private static let deviceStatusChannelName = "kr.suhsaechan.ballpen_shot/device_status"
  private static let readDeviceStatusMethod = "readDeviceStatus"
  // 오디오 세션 끄기 채널 (#1045, lib/core/config/native_channel_names.dart 와 같은 이름)
  private static let audioSessionChannelName = "kr.suhsaechan.ballpen_shot/audio_session"
  private static let releaseAudioSessionMethod = "releaseAudioSession"
  // App Store 코드 사용 시트 채널 (#1052, lib/core/config/native_channel_names.dart 와 같은 이름)
  private static let offerCodeChannelName = "kr.suhsaechan.ballpen_shot/offer_code"
  private static let presentOfferCodeMethod = "presentOfferCodeRedeemSheet"
  // 앱 밖 분석 채널 (#152, 엔진과 함께 유지)
  private var analysisContinuationChannel: AnalysisContinuationChannel?
  // 공유받은 영상 채널 (#332)
  private var sharedVideoChannel: SharedVideoChannel?
  // 영상 프레임 순차 읽기 채널 (#197, 자동 감지 프레임 읽기)
  private var videoFrameReaderChannel: VideoFrameReaderChannel?
  // 기기 메모리 예산 채널 (#223, 메모리 경고 관찰을 엔진과 함께 유지)
  private var memoryBudgetChannel: MemoryBudgetChannel?
  // 직전 프로세스 종료 정보 채널 (#224)
  private var processExitChannel: ProcessExitChannel?
  // 고정 크기 CoreML 히트맵 추론 채널 (#320, 테스트 빌드 가속 기본값)
  private var heatmapCoreMlChannel: HeatmapCoreMlChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 직전 실행 기록은 Dart 가 표식을 덮어쓰기 전에 읽음
    ProcessExitRecorder.shared.captureLaunch()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // 시스템·사용자가 앱을 끝낼 때(SIGKILL 제외): 이어 가기 카드를 "작업 실패"로 남기지 않음 (#476)
  override func applicationWillTerminate(_ application: UIApplication) {
    analysisContinuationChannel?.endContinuationBeforeTermination()
    super.applicationWillTerminate(application)
  }

  // 암시적 엔진 초기화 시점에 플러그인 등록 (UIScene 방식)
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerAppSettingsChannel(with: engineBridge.pluginRegistry)
    registerDeviceStatusChannel(with: engineBridge.pluginRegistry)
    registerAudioSessionChannel(with: engineBridge.pluginRegistry)
    registerOfferCodeChannel(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AnalysisContinuationChannel") {
      analysisContinuationChannel = AnalysisContinuationChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SharedVideoChannel") {
      sharedVideoChannel = SharedVideoChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "VideoFrameReaderChannel") {
      videoFrameReaderChannel = VideoFrameReaderChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MemoryBudgetChannel") {
      memoryBudgetChannel = MemoryBudgetChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ProcessExitChannel") {
      processExitChannel = ProcessExitChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HeatmapCoreMlChannel") {
      heatmapCoreMlChannel = HeatmapCoreMlChannel(messenger: registrar.messenger())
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

  // 기기 상태 (현장 디버깅, 영상 가져오기 전 저장 공간 확인): 모델 식별자, 남은 메모리, 남은 저장 공간, 배터리, 발열 (읽지 못한 값은 뺌)
  private func registerDeviceStatusChannel(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "DeviceStatusChannel") else { return }
    let channel = FlutterMethodChannel(
      name: AppDelegate.deviceStatusChannelName,
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == AppDelegate.readDeviceStatusMethod else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(AppDelegate.readDeviceStatus())
    }
  }

  // 오디오 세션 끄기 (켜진 채 섞어 재생 설정을 바꾸면 다른 앱의 음악이 끊김)
  private func registerAudioSessionChannel(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "AudioSessionChannel") else { return }
    let channel = FlutterMethodChannel(
      name: AppDelegate.audioSessionChannelName,
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == AppDelegate.releaseAudioSessionMethod else {
        result(FlutterMethodNotImplemented)
        return
      }
      do {
        try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        result(true)
      } catch {
        result(false)
      }
    }
  }

  // App Store 코드 사용 시트 (비소모성 상품 코드는 iOS 16.3부터): opened, unsupported, failed
  private func registerOfferCodeChannel(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "OfferCodeChannel") else { return }
    let channel = FlutterMethodChannel(
      name: AppDelegate.offerCodeChannelName,
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == AppDelegate.presentOfferCodeMethod else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard #available(iOS 16.3, *) else {
        result("unsupported")
        return
      }
      let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
      guard let windowScene = scene else {
        result("failed")
        return
      }
      Task { @MainActor in
        do {
          try await AppStore.presentOfferCodeRedeemSheet(in: windowScene)
          result("opened")
        } catch {
          result("failed")
        }
      }
    }
  }

  // 발열 상태: 0 보통, 1 약간, 2 심함, 3 위험 (ProcessInfo.ThermalState)
  private static func readDeviceStatus() -> [String: Any] {
    var systemInfo = utsname()
    uname(&systemInfo)
    let machineName = withUnsafePointer(to: &systemInfo.machine) {
      $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
    }
    // 시뮬레이터는 machine 이 arm64 라 흉내 내는 기기 식별자를 씀 (예: iPhone18,1)
    let model = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machineName
    var status: [String: Any] = [
      "model": model,
      "thermalState": ProcessInfo.processInfo.thermalState.rawValue,
      "isLowPowerMode": ProcessInfo.processInfo.isLowPowerModeEnabled,
    ]
    // 0 은 메모리 한도를 모르는 경우 (시뮬레이터 등) > 값 뺌
    let freeMemoryMb = os_proc_available_memory() / (1024 * 1024)
    if freeMemoryMb > 0 {
      status["freeMemoryMb"] = freeMemoryMb
    }
    // 앱 저장 공간 남은 양 (영상 가져오기 전 확인용, 읽지 못하면 뺌)
    if let freeBytes = try? URL(fileURLWithPath: NSHomeDirectory())
      .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
      .volumeAvailableCapacityForImportantUsage {
      status["freeDiskMb"] = Int(freeBytes / (1024 * 1024))
    }
    let device = UIDevice.current
    let wasMonitoring = device.isBatteryMonitoringEnabled
    device.isBatteryMonitoringEnabled = true
    if device.batteryLevel >= 0 {
      status["batteryPercent"] = Int((device.batteryLevel * 100).rounded())
    }
    device.isBatteryMonitoringEnabled = wasMonitoring
    return status
  }
}
