import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';

/// 현장 디버그 사건 값 만들기 (서버 계약 이름): 진행 신호 필드, 이어 가기 필드, 끝 사건 종류, 앱 상태 전환 사건 종류
abstract final class FieldDebugEventFields {
  /// 진행 신호 > 사건 필드 (단계, 진행률 소수 4자리, 남은 시간, 작업량)
  static Map<String, Object?> describeProgress(
    AnalysisTraceProgress progress,
  ) => <String, Object?>{
    'stage': progress.stageName,
    'progress': double.parse(progress.fraction.toStringAsFixed(4)),
    'etaMs': progress.remainingMilliseconds,
    'completedUnits': progress.completedUnits,
    'plannedUnits': progress.plannedUnits,
  };

  /// 끝 사건 종류: success > finish, failed > fail, 그 외(취소) > cancel
  static String finishEventTypeOf(String outcome) => switch (outcome) {
    'success' => 'finish',
    'failed' => 'fail',
    _ => 'cancel',
  };

  /// 앱 밖 이어 가기 (#281) > 사건 필드 (방식 이름, 못 이어 가는 사유)
  static Map<String, Object?> describeContinuation(
    String modeName,
    String? unavailableReason,
  ) => <String, Object?>{'mode': modeName, 'reason': unavailableReason};

  /// 앱 상태 전환 사건 종류: paused > background, resumed > foreground, 그 외 app_lifecycle
  static String lifecycleEventTypeOf(String stateName) => switch (stateName) {
    'paused' => 'background',
    'resumed' => 'foreground',
    _ => 'app_lifecycle',
  };
}
