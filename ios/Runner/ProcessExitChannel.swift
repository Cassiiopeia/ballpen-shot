import Flutter
import MetricKit
import UIKit

/// 직전 프로세스 종료 정보 채널 (#224): 앱 버전 비교(정식·테스트 공통) + 진단 수집(Dart 가 시작을 요청할 때만, 정식·테스트 빌드 공통 #491)
/// 채널 이름·메서드는 lib/core/config/native_channel_names.dart, previous_process_exit_reader.dart,
/// platform_ios_exit_diagnostics_reader.dart 와 같아야 함
final class ProcessExitChannel {
  static let channelName = "kr.suhsaechan.ballpen_shot/process_exit"
  private static let readPreviousProcessExitMethod = "readPreviousProcessExit"
  private static let startExitDiagnosticsMethod = "startExitDiagnostics"
  private static let readExitDiagnosticsMethod = "readExitDiagnostics"

  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: ProcessExitChannel.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let recorder = ProcessExitRecorder.shared
      switch call.method {
      case ProcessExitChannel.readPreviousProcessExitMethod:
        result(recorder.readPreviousProcessExit())
      case ProcessExitChannel.startExitDiagnosticsMethod:
        recorder.startDiagnostics()
        result(nil)
      case ProcessExitChannel.readExitDiagnosticsMethod:
        result(recorder.readDiagnostics())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// 직전 실행 기록: 실행 시작 때 직전 값 읽고 지움 > 이번 실행 값 기록 (생명주기·MetricKit 은 진단 시작 후에만)
/// 저장 위치: UserDefaults processExit.* (생명주기 값은 진단을 켠 빌드에서만 생김)
final class ProcessExitRecorder: NSObject, MXMetricManagerSubscriber {
  static let shared = ProcessExitRecorder()

  // UserDefaults 키: 마지막 실행의 앱 버전("버전+빌드"), 실행 시각(ms)
  private static let appVersionKey = "processExit.appVersion"
  private static let launchedAtKey = "processExit.launchedAtMs"
  // UserDefaults 키: 마지막 생명주기 상태(Dart IosLifecycleState 이름), 바뀐 시각(ms)
  private static let lifecycleStateKey = "processExit.lifecycleState"
  private static let lifecycleChangedAtKey = "processExit.lifecycleChangedAtMs"
  // UserDefaults 키: MetricKit 앱 종료 지표 누적 ("foreground.memoryResourceLimit" 등 > 횟수)
  private static let appExitMetricTotalsKey = "processExit.appExitMetricTotals"
  // lib/features/home/application/analyzing_shot_marker.dart 표식 파일 (Dart 가 덮어쓰기 전에 읽음)
  private static let analyzingMarkerRelativePath = "analysis_marker/preferences.json"
  private static let analyzingShotIdKey = "analyzingShotId"
  // 호출 스택 요약 최대 프레임 수
  private static let maximumCallStackFrameCount = 8

  private let defaults = UserDefaults.standard
  private var previousAppVersion: String?
  private var currentAppVersion = ""
  private var previousLaunchedAtMs: Double?
  private var previousLifecycleState: String?
  private var previousLifecycleChangedAtMs: Double?
  private var hasAnalyzingMarker = false
  // 이번 실행이 새 지표를 받기 전의 앱 종료 횟수 (끊김 뒤 증가분 기준)
  private var exitMetricTotalsAtLaunch: [String: Any]?
  // 직전 실행 크래시 진단 (MetricKit 이 이번 실행 중 늦게 전달할 수 있음, 메인 큐에서만 읽고 씀)
  private var previousCrashDiagnostic: [String: Any]?
  private var isLaunchCaptured = false
  private var isDiagnosticsStarted = false

  /// 실행 시작 (didFinishLaunching, Dart 시작 전): 직전 값 읽기 > 생명주기 기록 지움 > 이번 버전·시각 기록
  func captureLaunch() {
    guard !isLaunchCaptured else { return }
    isLaunchCaptured = true
    previousAppVersion = defaults.string(forKey: ProcessExitRecorder.appVersionKey)
    previousLaunchedAtMs = defaults.object(forKey: ProcessExitRecorder.launchedAtKey) as? Double
    previousLifecycleState = defaults.string(forKey: ProcessExitRecorder.lifecycleStateKey)
    previousLifecycleChangedAtMs = defaults.object(forKey: ProcessExitRecorder.lifecycleChangedAtKey) as? Double
    hasAnalyzingMarker = ProcessExitRecorder.readAnalyzingMarker()
    exitMetricTotalsAtLaunch = defaults.dictionary(forKey: ProcessExitRecorder.appExitMetricTotalsKey)
    // 진단을 켜지 않은 실행에서 직전 값이 다음 실행까지 남지 않게
    defaults.removeObject(forKey: ProcessExitRecorder.lifecycleStateKey)
    defaults.removeObject(forKey: ProcessExitRecorder.lifecycleChangedAtKey)
    let info = Bundle.main.infoDictionary
    let shortVersion = info?["CFBundleShortVersionString"] as? String ?? ""
    let buildNumber = info?["CFBundleVersion"] as? String ?? ""
    currentAppVersion = "\(shortVersion)+\(buildNumber)"
    defaults.set(currentAppVersion, forKey: ProcessExitRecorder.appVersionKey)
    defaults.set(ProcessExitRecorder.nowMs(), forKey: ProcessExitRecorder.launchedAtKey)
  }

  /// 재시도 판정용 (정식 공통): 앱 버전이 바뀌었으면 packageUpdated, 그 외 unknown (처음 실행 포함)
  func readPreviousProcessExit() -> [String: Any] {
    guard let previousAppVersion, previousAppVersion != currentAppVersion else {
      return ["reason": "unknown"]
    }
    return [
      "reason": "packageUpdated",
      "description": "app version \(previousAppVersion) -> \(currentAppVersion)",
    ]
  }

  /// 진단 시작 (Dart 크래시 보고가 호출, 정식·테스트 공통): 생명주기 기록 + MetricKit 구독 (여러 번 불러도 한 번)
  func startDiagnostics() {
    guard !isDiagnosticsStarted else { return }
    isDiagnosticsStarted = true
    let center = NotificationCenter.default
    let stateByNotification: [(Notification.Name, String)] = [
      (UIApplication.didBecomeActiveNotification, "foreground"),
      (UIApplication.willResignActiveNotification, "inactive"),
      (UIApplication.didEnterBackgroundNotification, "background"),
      (UIApplication.willTerminateNotification, "terminated"),
    ]
    for (name, state) in stateByNotification {
      center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        self?.recordLifecycleState(state)
      }
    }
    // 시작 시점 상태 (이후 알림이 덮어씀)
    let isActive = UIApplication.shared.applicationState == .active
    recordLifecycleState(isActive ? "foreground" : "background")
    MXMetricManager.shared.add(self)
  }

  /// 직전 실행 진단: 마지막 생명주기 상태·시각, 분석 중 표식, 크래시 진단, 앱 종료 지표 누적 (없는 값은 뺌)
  func readDiagnostics() -> [String: Any] {
    var diagnostics: [String: Any] = ["hasAnalyzingMarker": hasAnalyzingMarker]
    diagnostics["lastLifecycleState"] = previousLifecycleState
    diagnostics["lastLifecycleChangedAtMs"] = previousLifecycleChangedAtMs.map { Int64($0) }
    diagnostics["metricKitCrash"] = previousCrashDiagnostic
    diagnostics["appExitMetricAtLaunch"] = exitMetricTotalsAtLaunch
    if let totals = defaults.dictionary(forKey: ProcessExitRecorder.appExitMetricTotalsKey), !totals.isEmpty {
      diagnostics["appExitMetric"] = totals
    }
    return diagnostics
  }

  private func recordLifecycleState(_ state: String) {
    defaults.set(state, forKey: ProcessExitRecorder.lifecycleStateKey)
    defaults.set(ProcessExitRecorder.nowMs(), forKey: ProcessExitRecorder.lifecycleChangedAtKey)
  }

  // MARK: MetricKit (iOS 15 이상 크래시 진단은 다음 실행 직후 전달, 지표는 하루 단위)

  func didReceive(_ payloads: [MXDiagnosticPayload]) {
    // 직전 실행 시작 이후 끝난 진단 묶음만 직전 실행 것으로 봄 (가장 최근 1건)
    let previousLaunchedAt = previousLaunchedAtMs.map { Date(timeIntervalSince1970: $0 / 1000) } ?? .distantPast
    let latestCrash = payloads
      .filter { $0.timeStampEnd >= previousLaunchedAt }
      .flatMap { payload in (payload.crashDiagnostics ?? []).map { (payload.timeStampEnd, $0) } }
      .max { $0.0 < $1.0 }
    guard let (crashedAt, crash) = latestCrash else { return }
    let summary = ProcessExitRecorder.summarize(crash, crashedAt: crashedAt)
    DispatchQueue.main.async { [weak self] in self?.previousCrashDiagnostic = summary }
  }

  func didReceive(_ payloads: [MXMetricPayload]) {
    let exitMetrics = payloads.compactMap { $0.applicationExitMetrics }
    guard !exitMetrics.isEmpty else { return }
    DispatchQueue.main.async { [weak self] in self?.accumulate(exitMetrics) }
  }

  /// 하루 단위 누적 지표 > 키별 합산 (개별 종료와 맞출 수 없어 받은 값을 더하기만)
  private func accumulate(_ exitMetrics: [MXAppExitMetric]) {
    var totals = defaults.dictionary(forKey: ProcessExitRecorder.appExitMetricTotalsKey) as? [String: Int] ?? [:]
    for metric in exitMetrics {
      let foreground = metric.foregroundExitData
      let background = metric.backgroundExitData
      let counts: [String: Int] = [
        "foreground.normal": foreground.cumulativeNormalAppExitCount,
        "foreground.memoryResourceLimit": foreground.cumulativeMemoryResourceLimitExitCount,
        "foreground.watchdog": foreground.cumulativeAppWatchdogExitCount,
        "foreground.badAccess": foreground.cumulativeBadAccessExitCount,
        "foreground.illegalInstruction": foreground.cumulativeIllegalInstructionExitCount,
        "foreground.abnormal": foreground.cumulativeAbnormalExitCount,
        "background.normal": background.cumulativeNormalAppExitCount,
        "background.memoryResourceLimit": background.cumulativeMemoryResourceLimitExitCount,
        "background.memoryPressure": background.cumulativeMemoryPressureExitCount,
        "background.watchdog": background.cumulativeAppWatchdogExitCount,
        "background.cpuResourceLimit": background.cumulativeCPUResourceLimitExitCount,
        "background.badAccess": background.cumulativeBadAccessExitCount,
        "background.illegalInstruction": background.cumulativeIllegalInstructionExitCount,
        "background.abnormal": background.cumulativeAbnormalExitCount,
        "background.suspendedWithLockedFile": background.cumulativeSuspendedWithLockedFileExitCount,
        "background.taskAssertionTimeout": background.cumulativeBackgroundTaskAssertionTimeoutExitCount,
      ]
      for (key, count) in counts {
        totals[key, default: 0] += count
      }
      totals["payloadCount", default: 0] += 1
    }
    defaults.set(totals, forKey: ProcessExitRecorder.appExitMetricTotalsKey)
  }

  /// 크래시 진단 > 요약: 예외 타입·코드, 시그널, 종료 사유, 앱 버전, 시각, 호출 스택 요약(바이너리+오프셋)
  private static func summarize(_ crash: MXCrashDiagnostic, crashedAt: Date) -> [String: Any] {
    var summary: [String: Any] = [
      "appVersion": crash.metaData.applicationBuildVersion,
      "crashedAtMs": Int64(crashedAt.timeIntervalSince1970 * 1000),
    ]
    summary["exceptionType"] = crash.exceptionType?.intValue
    summary["exceptionCode"] = crash.exceptionCode?.intValue
    summary["signal"] = crash.signal?.intValue
    summary["terminationReason"] = crash.terminationReason
    summary["callStack"] = summarizeCallStack(crash.callStackTree.jsonRepresentation())
    return summary
  }

  /// 호출 스택 JSON > 크래시 스레드의 위쪽 프레임 "바이너리+오프셋" 목록 (읽지 못하면 빈 목록)
  private static func summarizeCallStack(_ callStackJson: Data) -> [String] {
    guard
      let tree = try? JSONSerialization.jsonObject(with: callStackJson) as? [String: Any],
      let callStacks = tree["callStacks"] as? [[String: Any]]
    else { return [] }
    let crashedThread = callStacks.first { $0["threadAttributed"] as? Bool == true } ?? callStacks.first
    var frame = (crashedThread?["callStackRootFrames"] as? [[String: Any]])?.first
    var frames: [String] = []
    while let currentFrame = frame, frames.count < maximumCallStackFrameCount {
      let binaryName = currentFrame["binaryName"] as? String ?? "?"
      let offset = currentFrame["offsetIntoBinaryTextSegment"] as? Int ?? 0
      frames.append("\(binaryName)+\(offset)")
      frame = (currentFrame["subFrames"] as? [[String: Any]])?.first
    }
    return frames
  }

  /// 분석 중 표식: {앱 지원 폴더}/analysis_marker/preferences.json 의 analyzingShotId 가 비어 있지 않으면 true
  private static func readAnalyzingMarker() -> Bool {
    guard
      let supportDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
      let markerData = try? Data(contentsOf: supportDirectory.appendingPathComponent(analyzingMarkerRelativePath)),
      let marker = try? JSONSerialization.jsonObject(with: markerData) as? [String: Any],
      let analyzingShotId = marker[analyzingShotIdKey] as? String
    else { return false }
    return !analyzingShotId.isEmpty
  }

  private static func nowMs() -> Double {
    Date().timeIntervalSince1970 * 1000
  }
}
