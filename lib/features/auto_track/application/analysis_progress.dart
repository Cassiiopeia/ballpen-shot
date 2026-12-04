import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';

/// 분석 진행 한 시점 (화면 표시용): 단계, 진행률 0..1, 시작 시각, 남은 시간
/// 진행률·단계는 앞으로만 감 (분석 경로가 물러나 낮은 값이 와도 표시는 뒤로 가지 않음)
/// 남은 시간은 분석 서비스가 신호를 줄 때만 (없으면 null > 화면은 경과 시간 표시)
@immutable
class AnalysisProgress {
  const AnalysisProgress({
    this.stage = AutoTrackStage.readingSound,
    this.fraction = 0,
    this.startedAt,
    this.estimatedRemaining,
  });

  /// 지금 시작한 분석 (경과 시간 기준점)
  AnalysisProgress.startedNow({DateTime Function() readNow = DateTime.now})
    : this(startedAt: readNow());

  static const AnalysisProgress notStarted = AnalysisProgress();
  static const AnalysisProgress completed = AnalysisProgress(
    stage: AutoTrackStage.buildingTrajectory,
    fraction: 1,
  );

  final AutoTrackStage stage;
  // 0..1, 앞으로만
  final double fraction;
  // 분석을 시작한 시각 (대기 중이면 null)
  final DateTime? startedAt;
  // 분석 서비스가 알려 준 남은 시간 (모르면 null)
  final Duration? estimatedRemaining;

  /// 새 보고 반영: 진행률은 큰 쪽, 단계는 뒤 단계, 남은 시간은 새 값 그대로
  AnalysisProgress advancedTo(
    AutoTrackStage reportedStage,
    double reportedFraction, {
    Duration? estimatedRemaining,
  }) {
    final double clampedFraction = reportedFraction.clamp(0.0, 1.0);
    return AnalysisProgress(
      stage: reportedStage.index > stage.index ? reportedStage : stage,
      fraction: clampedFraction > fraction ? clampedFraction : fraction,
      startedAt: startedAt,
      estimatedRemaining: estimatedRemaining,
    );
  }

  /// 시작 뒤 지난 시간 (시작 전이면 null)
  Duration? elapsedAt(DateTime now) {
    final DateTime? startedAt = this.startedAt;
    if (startedAt == null) return null;
    final Duration elapsed = now.difference(startedAt);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  @override
  bool operator ==(Object other) =>
      other is AnalysisProgress &&
      other.stage == stage &&
      other.fraction == fraction &&
      other.startedAt == startedAt &&
      other.estimatedRemaining == estimatedRemaining;

  @override
  int get hashCode =>
      Object.hash(stage, fraction, startedAt, estimatedRemaining);
}
