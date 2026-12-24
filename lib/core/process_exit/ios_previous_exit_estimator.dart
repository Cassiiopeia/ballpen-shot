import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';

/// iOS 직전 종료 추정 사유: packageUpdated 앱 버전 바뀜, crash MetricKit 크래시 진단,
/// interruptedWhileAnalyzing 포그라운드 분석 중 끊김(원인 모름, 메모리·감시 종료 구분 불가), systemOrUser 백그라운드·비활성·정상 종료 뒤 끊김(시스템·사용자 구분 불가),
/// unknown 그 외 (포그라운드 분석 밖 끊김, 첫 기록)
enum IosPreviousExitReason {
  packageUpdated,
  crash,
  interruptedWhileAnalyzing,
  systemOrUser,
  unknown,
}

/// iOS 마지막 생명주기 상태 (ios ProcessExitChannel.swift 가 기록하는 이름)
enum IosLifecycleState { foreground, inactive, background, terminated }

/// iOS 직전 종료 추정: 앱 버전 비교 + 네이티브 진단 > previousProcess 모양
/// 우선순위 4단계: 버전 바뀜 > 크래시 진단 > 포그라운드 분석 중 > 백그라운드·비활성·정상 종료
abstract final class IosPreviousExitEstimator {
  // 진단 채널 응답 키 (ios ProcessExitChannel.swift readDiagnostics 와 같아야 함)
  static const String lastLifecycleStateKey = 'lastLifecycleState';
  static const String lastLifecycleChangedAtKey = 'lastLifecycleChangedAtMs';
  static const String hasAnalyzingMarkerKey = 'hasAnalyzingMarker';
  static const String metricKitCrashKey = 'metricKitCrash';
  static const String appExitMetricKey = 'appExitMetric';
  static const String appExitMetricAtLaunchKey = 'appExitMetricAtLaunch';
  // 크래시 진단 안 크래시 시각 키
  static const String _crashedAtKey = 'crashedAtMs';

  /// 추정 사유와 추정 여부: 버전 바뀜·크래시 진단은 확정, 생명주기로 고른 사유만 추정
  static ({IosPreviousExitReason reason, bool isEstimated}) estimateReason({
    required bool isAppVersionChanged,
    required bool hasCrashDiagnostic,
    required IosLifecycleState? lastLifecycleState,
    required bool hasAnalyzingMarker,
  }) {
    if (isAppVersionChanged) {
      return (reason: IosPreviousExitReason.packageUpdated, isEstimated: false);
    }
    if (hasCrashDiagnostic) {
      return (reason: IosPreviousExitReason.crash, isEstimated: false);
    }
    return switch (lastLifecycleState) {
      IosLifecycleState.foreground when hasAnalyzingMarker => (
        reason: IosPreviousExitReason.interruptedWhileAnalyzing,
        isEstimated: true,
      ),
      IosLifecycleState.inactive ||
      IosLifecycleState.background ||
      IosLifecycleState.terminated => (
        reason: IosPreviousExitReason.systemOrUser,
        isEstimated: true,
      ),
      _ => (reason: IosPreviousExitReason.unknown, isEstimated: false),
    };
  }

  /// 버전 비교 결과 + 진단 채널 응답 > debug.json previousProcess (Android 와 같은 4개 키 + iOS 전용 키)
  static Map<String, Object?> toPreviousProcessJson({
    required PreviousProcessExit versionExit,
    required Map<Object?, Object?> diagnostics,
  }) {
    final Object? crash = diagnostics[metricKitCrashKey];
    final Map<Object?, Object?>? crashDiagnostic = crash is Map ? crash : null;
    final IosLifecycleState? lastLifecycleState = IosLifecycleState.values
        .where(
          (IosLifecycleState state) =>
              state.name == diagnostics[lastLifecycleStateKey],
        )
        .firstOrNull;
    final bool hasAnalyzingMarker = diagnostics[hasAnalyzingMarkerKey] == true;
    final bool isAppVersionChanged =
        versionExit.reason == PreviousProcessExitReason.packageUpdated;
    final ({IosPreviousExitReason reason, bool isEstimated}) estimate =
        estimateReason(
          isAppVersionChanged: isAppVersionChanged,
          hasCrashDiagnostic: crashDiagnostic != null,
          lastLifecycleState: lastLifecycleState,
          hasAnalyzingMarker: hasAnalyzingMarker,
        );
    return <String, Object?>{
      'exitReason': estimate.reason.name,
      'rawReasonCode': null,
      'description': _describe(
        estimate.reason,
        versionExit: versionExit,
        crashDiagnostic: crashDiagnostic,
        lastLifecycleState: lastLifecycleState,
        hasAnalyzingMarker: hasAnalyzingMarker,
      ),
      'exitedAt': estimate.reason == IosPreviousExitReason.crash
          ? _toIsoTime(crashDiagnostic?[_crashedAtKey])
          : null,
      'isEstimated': estimate.isEstimated,
      'lastLifecycleState': lastLifecycleState?.name,
      'lastLifecycleChangedAt': _toIsoTime(
        diagnostics[lastLifecycleChangedAtKey],
      ),
      'hasAnalyzingMarker': hasAnalyzingMarker,
      'metricKitCrash': crashDiagnostic,
      'appExitMetric': diagnostics[appExitMetricKey],
      'appExitMetricAtLaunch': diagnostics[appExitMetricAtLaunchKey],
    };
  }

  /// 사유별 설명 (로그 문구 규칙: 영어 짧은 구)
  static String _describe(
    IosPreviousExitReason reason, {
    required PreviousProcessExit versionExit,
    required Map<Object?, Object?>? crashDiagnostic,
    required IosLifecycleState? lastLifecycleState,
    required bool hasAnalyzingMarker,
  }) => switch (reason) {
    IosPreviousExitReason.packageUpdated =>
      versionExit.description ?? 'app version changed',
    IosPreviousExitReason.crash =>
      'metricKit crash : signal=${crashDiagnostic?['signal']}'
          ' exceptionType=${crashDiagnostic?['exceptionType']}',
    _ =>
      'lastState=${lastLifecycleState?.name ?? 'unrecorded'}'
          ' analyzing=$hasAnalyzingMarker',
  };

  static String? _toIsoTime(Object? milliseconds) => milliseconds is int
      ? DateTime.fromMillisecondsSinceEpoch(milliseconds).toIso8601String()
      : null;
}
