import BackgroundTasks
import Flutter
import UIKit
import UserNotifications

/// 앱 밖 분석 채널 (#152): 이어 가기 시작·갱신·끝내기, 완료 알림, 알림 권한 읽기·요청
/// 이어 가기 2가지: iOS 26 이상 BGContinuedProcessingTask(시스템 진행 화면) > 안 되면 beginBackgroundTask(허락된 시간까지)
/// 채널 이름·메서드는 lib/core/config/native_channel_names.dart, method_channel_analysis_continuation_platform.dart 와 같아야 함
final class AnalysisContinuationChannel {
  static let channelName = "kr.suhsaechan.ballpen_shot/analysis_continuation"
  // Info.plist BGTaskSchedulerPermittedIdentifiers 의 "kr.suhsaechan.ballpenShot.analysis.*" 에 맞음
  private static let continuedTaskIdentifier = "kr.suhsaechan.ballpenShot.analysis.shots"
  // Dart AnalysisContinuationMode·AnalysisContinuationEvent 이름
  private static let modeContinued = "continued"
  private static let modeLimited = "limited"
  private static let modeUnavailable = "unavailable"
  private static let eventContinuationEnded = "continuationEnded"
  // 시스템 진행 화면의 진행 단위 (0..100 %)
  private static let progressUnitCount: Int64 = 100
  // 시간 만료 뒤 Dart가 멈춤을 처리할 여유 (초, 만료 처리기 안에서 기다릴 수 있는 시간 안)
  private static let expirationGraceSeconds: TimeInterval = 1

  private let channel: FlutterMethodChannel
  private var backgroundTaskIdentifier: UIBackgroundTaskIdentifier = .invalid
  // 실행 중인 BGContinuedProcessingTask (iOS 26 이상, 타입을 감추려 BGTask 로 보관)
  private var continuedTask: BGTask?
  private var isContinuedTaskRegistered = false
  // 제출한 작업을 아직 원하는지 (시작 전에 끝내기가 오면 시작되자마자 끝냄)
  private var isContinuedTaskWanted = false
  private var latestTitle = ""
  private var latestDetail = ""
  // 시스템이 작업을 끝낼 때의 제목·한 줄
  private var pausedTitle = ""
  private var pausedDetail = ""
  private var latestPercent: Int64 = 0

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: AnalysisContinuationChannel.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "startContinuation":
      storeProgress(arguments)
      result(startContinuation())
    case "updateContinuation":
      storeProgress(arguments)
      publishProgress()
      result(nil)
    case "stopContinuation":
      finishContinuation(isSuccess: true)
      result(nil)
    case "showCompletionNotification":
      showCompletion(title: arguments?["title"] as? String ?? "", detail: arguments?["detail"] as? String)
      result(nil)
    case "readNotificationStatus":
      readNotificationStatus(result)
    case "requestNotificationPermission":
      requestNotificationPermission(result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// 저전력 모드면 앱 안에서만 > iOS 26 이상 시스템 진행 작업 > 아니면 허락된 시간까지
  private func startContinuation() -> String {
    if ProcessInfo.processInfo.isLowPowerModeEnabled { return AnalysisContinuationChannel.modeUnavailable }
    finishContinuation(isSuccess: true)
    if submitContinuedTask() { return AnalysisContinuationChannel.modeContinued }
    return beginLimitedTask() ? AnalysisContinuationChannel.modeLimited : AnalysisContinuationChannel.modeUnavailable
  }

  /// 시스템 진행 작업 제출 (iOS 26 이상, 사용자 동작으로 시작한 분석이라 앱이 앞에 있을 때 호출됨)
  private func submitContinuedTask() -> Bool {
    #if compiler(>=6.2)
      guard #available(iOS 26.0, *) else { return false }
      if !isContinuedTaskRegistered {
        // 같은 식별자 두 번 등록은 앱 종료라 한 번만
        isContinuedTaskRegistered = BGTaskScheduler.shared.register(
          forTaskWithIdentifier: AnalysisContinuationChannel.continuedTaskIdentifier,
          using: .main
        ) { [weak self] task in
          self?.onContinuedTaskLaunched(task)
        }
      }
      guard isContinuedTaskRegistered else { return false }
      let request = BGContinuedProcessingTaskRequest(
        identifier: AnalysisContinuationChannel.continuedTaskIdentifier,
        title: latestTitle,
        subtitle: latestDetail
      )
      // 바로 시작할 수 없으면 대기 대신 실패 (앱 안 분석은 그대로 진행)
      request.strategy = .fail
      do {
        try BGTaskScheduler.shared.submit(request)
        isContinuedTaskWanted = true
        return true
      } catch {
        return false
      }
    #else
      return false
    #endif
  }

  #if compiler(>=6.2)
    /// 시스템이 작업을 시작함: 진행 단위 설정 > 만료(시간 제한, 진행 화면에서 중단) 시 Dart에 알림
    @available(iOS 26.0, *)
    private func onContinuedTaskLaunched(_ task: BGTask) {
      guard let continuedTask = task as? BGContinuedProcessingTask, isContinuedTaskWanted else {
        task.setTaskCompleted(success: true)
        return
      }
      self.continuedTask = continuedTask
      continuedTask.progress.totalUnitCount = AnalysisContinuationChannel.progressUnitCount
      continuedTask.expirationHandler = { [weak self] in
        DispatchQueue.main.async {
          guard let self, self.continuedTask === continuedTask else { return }
          self.continuedTask = nil
          self.channel.invokeMethod(AnalysisContinuationChannel.eventContinuationEnded, arguments: nil)
          // 분석은 앱에서 이어지므로 실패 줄을 남기지 않음 (#556)
          continuedTask.updateTitle(self.pausedTitle, subtitle: self.pausedDetail)
          continuedTask.setTaskCompleted(success: true)
        }
      }
      publishProgress()
    }
  #endif

  /// 허락된 시간까지 이어 가기: 만료 직전 Dart에 알려 멈추게 한 뒤 작업 끝냄
  private func beginLimitedTask() -> Bool {
    backgroundTaskIdentifier = UIApplication.shared.beginBackgroundTask(withName: "analysis") { [weak self] in
      guard let self else { return }
      let expiringIdentifier = self.backgroundTaskIdentifier
      self.backgroundTaskIdentifier = .invalid
      self.channel.invokeMethod(AnalysisContinuationChannel.eventContinuationEnded, arguments: nil)
      DispatchQueue.main.asyncAfter(deadline: .now() + AnalysisContinuationChannel.expirationGraceSeconds) {
        UIApplication.shared.endBackgroundTask(expiringIdentifier)
      }
    }
    return backgroundTaskIdentifier != .invalid
  }

  /// 시스템 진행 화면 갱신 (제목·한 줄·진행률)
  private func publishProgress() {
    #if compiler(>=6.2)
      if #available(iOS 26.0, *), let continuedTask = continuedTask as? BGContinuedProcessingTask {
        continuedTask.progress.completedUnitCount = latestPercent
        continuedTask.updateTitle(latestTitle, subtitle: latestDetail)
      }
    #endif
  }

  /// 앱이 끝나기 직전: 대기열은 다음 실행에서 이어지므로 성공으로 닫아 시스템 카드가 "작업 실패"로 남지 않게 함
  func endContinuationBeforeTermination() {
    showPausedTitle()
    finishContinuation(isSuccess: true)
  }

  /// 남는 카드에 "분석 중" 진행 문구 대신 멈춤 문구 표시 (iOS 26 이상, 만료 경로와 같은 문구)
  private func showPausedTitle() {
    #if compiler(>=6.2)
      if #available(iOS 26.0, *), let continuedTask = continuedTask as? BGContinuedProcessingTask, !pausedTitle.isEmpty {
        continuedTask.updateTitle(pausedTitle, subtitle: pausedDetail)
      }
    #endif
  }

  /// 이어 가기 끝내기 (두 방식 공통, 없으면 아무것도 안 함)
  private func finishContinuation(isSuccess: Bool) {
    isContinuedTaskWanted = false
    if let task = continuedTask {
      continuedTask = nil
      task.setTaskCompleted(success: isSuccess)
    }
    if backgroundTaskIdentifier != .invalid {
      UIApplication.shared.endBackgroundTask(backgroundTaskIdentifier)
      backgroundTaskIdentifier = .invalid
    }
  }

  private func storeProgress(_ arguments: [String: Any]?) {
    latestTitle = arguments?["title"] as? String ?? latestTitle
    latestDetail = arguments?["detail"] as? String ?? latestDetail
    pausedTitle = arguments?["pausedTitle"] as? String ?? pausedTitle
    pausedDetail = arguments?["pausedDetail"] as? String ?? pausedDetail
    latestPercent = Int64(arguments?["percent"] as? Int ?? Int(latestPercent))
  }

  /// 완료 알림 한 건 (바로 표시, 권한 확인은 Dart 쪽)
  private func showCompletion(title: String, detail: String?) {
    let content = UNMutableNotificationContent()
    content.title = title
    if let detail { content.body = detail }
    content.sound = .default
    let request = UNNotificationRequest(identifier: "analysis.completion", content: content, trigger: nil)
    UNUserNotificationCenter.current().add(request)
  }

  /// 알림 상태: 허용(임시 허용 포함) granted, 거절 denied, 아직 묻지 않음 notDetermined
  private func readNotificationStatus(_ result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let status: String
      switch settings.authorizationStatus {
      case .notDetermined: status = "notDetermined"
      case .denied: status = "denied"
      default: status = "granted"
      }
      DispatchQueue.main.async { result(status) }
    }
  }

  private func requestNotificationPermission(_ result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { isGranted, _ in
      DispatchQueue.main.async { result(isGranted ? "granted" : "denied") }
    }
  }
}
