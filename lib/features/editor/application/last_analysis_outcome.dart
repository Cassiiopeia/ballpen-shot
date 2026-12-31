import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';

/// 지난 분석 결과 종류: notAnalyzed 분석 기록 없음, shotsFound 타구 찾음, possiblesOnly 후보만, notFound 못 찾음, failed 실패
enum LastAnalysisOutcomeKind {
  notAnalyzed,
  shotsFound,
  possiblesOnly,
  notFound,
  failed,
}

/// 분석 탭 머리 아래 한 줄용 지난 분석 결과: 종류, 타구 또는 후보 수, 단계를 빼고 분석했는지
@immutable
class LastAnalysisOutcome {
  const LastAnalysisOutcome(
    this.kind, {
    this.count = 0,
    this.hasSkippedStage = false,
  });

  static const LastAnalysisOutcome notAnalyzed = LastAnalysisOutcome(
    LastAnalysisOutcomeKind.notAnalyzed,
  );
  static const LastAnalysisOutcome failed = LastAnalysisOutcome(
    LastAnalysisOutcomeKind.failed,
  );
  static const LastAnalysisOutcome notFound = LastAnalysisOutcome(
    LastAnalysisOutcomeKind.notFound,
  );

  final LastAnalysisOutcomeKind kind;
  final int count;
  // 메모리 부족 재시도로 비행 잇기를 뺀 결과: 다시 분석하면 선이 다를 수 있음 (#1097)
  final bool hasSkippedStage;

  /// 찾은 수 > 결과 (타구 우선, 후보만, 없으면 못 찾음)
  static LastAnalysisOutcome fromCounts({
    required int confirmedShotCount,
    required int possibleShotCount,
    bool hasSkippedStage = false,
  }) {
    if (confirmedShotCount > 0) {
      return LastAnalysisOutcome(
        LastAnalysisOutcomeKind.shotsFound,
        count: confirmedShotCount,
        hasSkippedStage: hasSkippedStage,
      );
    }
    if (possibleShotCount > 0) {
      return LastAnalysisOutcome(
        LastAnalysisOutcomeKind.possiblesOnly,
        count: possibleShotCount,
        hasSkippedStage: hasSkippedStage,
      );
    }
    return notFound;
  }

  /// 저장된 샷 기록 > 결과 (대기·분석 중이면 null = 줄 숨김)
  static LastAnalysisOutcome? fromShot(Shot shot) {
    final ShotAnalysis? analysis = shot.analysis;
    if (analysis == null) return notAnalyzed;
    return switch (analysis.status) {
      ShotAnalysisStatus.pending => null,
      ShotAnalysisStatus.failed => failed,
      ShotAnalysisStatus.finished => fromCounts(
        confirmedShotCount: analysis.confirmedShotCount,
        possibleShotCount: analysis.possibleShotCount,
        hasSkippedStage: analysis.isStageSkippedForMemory,
      ),
    };
  }

  /// 대기열에서 끝난 새 영상 결과 > 결과 (결과 없으면 null = 아직 분석 중일 수 있어 숨김)
  static LastAnalysisOutcome? fromResult(AutoTrackResult? autoTrackResult) {
    if (autoTrackResult == null) return null;
    return fromCounts(
      confirmedShotCount: autoTrackResult.confirmedShots.length,
      possibleShotCount: autoTrackResult.possibleShots.length,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LastAnalysisOutcome &&
      other.kind == kind &&
      other.count == count &&
      other.hasSkippedStage == hasSkippedStage;

  @override
  int get hashCode => Object.hash(kind, count, hasSkippedStage);
}
