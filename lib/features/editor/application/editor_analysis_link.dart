import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart';

import '../../../core/failure/failure_reason.dart';
import '../../auto_track/application/analysis_progress.dart';
import '../../auto_track/application/auto_track_result.dart';

/// 화면 밖 분석 단계: idle 작업 없음, waiting 차례 대기, analyzing 분석 중, finished 끝남, failed 실패
enum EditorAnalysisPhase { idle, waiting, analyzing, finished, failed }

/// 편집 중인 샷의 화면 밖 분석 한 시점: 단계, 세부 단계·진행률, 초안 타구, 끝난 결과
@immutable
class EditorAnalysisSnapshot {
  const EditorAnalysisSnapshot({
    this.phase = EditorAnalysisPhase.idle,
    this.progress = AnalysisProgress.notStarted,
    this.waitingAheadCount = 0,
    this.remainingJobCount = 0,
    this.draftShots = const <AutoTrackCandidate>[],
    this.autoTrackResult,
    this.failureReason,
  });

  final EditorAnalysisPhase phase;
  // analyzing일 때의 단계·진행률·시작 시각
  final AnalysisProgress progress;
  // waiting일 때 앞에 남은 분석 수 (분석 중인 것 포함)
  final int waitingAheadCount;
  // analyzing일 때 이 영상 뒤에 남은 분석 수
  final int remainingJobCount;
  // analyzing일 때 먼저 나온 확정 타구 (#314)
  final List<AutoTrackCandidate> draftShots;
  // finished일 때만
  final AutoTrackResult? autoTrackResult;
  // failed일 때만
  final FailureReason? failureReason;

  bool get isActive =>
      phase == EditorAnalysisPhase.waiting ||
      phase == EditorAnalysisPhase.analyzing;

  @override
  bool operator ==(Object other) =>
      other is EditorAnalysisSnapshot &&
      other.phase == phase &&
      other.progress == progress &&
      other.waitingAheadCount == waitingAheadCount &&
      other.remainingJobCount == remainingJobCount &&
      identical(other.draftShots, draftShots) &&
      identical(other.autoTrackResult, autoTrackResult) &&
      other.failureReason == failureReason;

  @override
  int get hashCode => Object.hash(
    phase,
    progress,
    waitingAheadCount,
    remainingJobCount,
    draftShots,
    autoTrackResult,
    failureReason,
  );
}

/// 편집기와 화면 밖 분석(분석 대기열)의 연결: 진행 상황 구독, 다시 분석, 분석 취소
/// 대기열을 아는 쪽이 만들어 편집 대상에 넣음 (편집기를 닫아도 분석은 계속됨)
@immutable
class EditorAnalysisLink {
  const EditorAnalysisLink({
    required this.snapshot,
    required this.restartAnalysis,
    required this.cancelAnalysis,
  });

  final ProviderListenable<EditorAnalysisSnapshot> snapshot;
  final void Function() restartAnalysis;
  final void Function() cancelAnalysis;
}
