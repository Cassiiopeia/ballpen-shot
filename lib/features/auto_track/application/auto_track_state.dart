import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_trace.dart';

/// 자동 감지 진행 단계: idle 없음, analyzing 분석 중, awaitingApply 확인된 타구 적용 대기, failed 실패(다시 분석 전까지 유지)
enum AutoTrackStatus { idle, analyzing, awaitingApply, failed }

/// 잠깐 보여 주는 알림: none 없음, shotsApplied 타구 궤적을 만듦, pickedPointsFound 고른 타격 순간에서 점을 찾음, possiblesMarked 후보만 표시함, notFound 못 찾음
enum AutoTrackNotice {
  none,
  shotsApplied,
  pickedPointsFound,
  possiblesMarked,
  notFound,
}

/// 자동 감지 화면 상태: 단계, 진행률, 초안 타구, 확인된 타구, 후보, 알림
@immutable
class AutoTrackState {
  const AutoTrackState({
    this.status = AutoTrackStatus.idle,
    this.progress = AnalysisProgress.notStarted,
    this.waitingAheadCount,
    this.remainingJobCount = 0,
    this.failureReason,
    this.draftShots = const <AutoTrackCandidate>[],
    this.confirmedShots = const <AutoTrackCandidate>[],
    this.possibleShots = const <AutoTrackCandidate>[],
    this.selectedPossibleIndex,
    this.notice = AutoTrackNotice.none,
    this.noticeCount = 0,
    this.canAnalyze = false,
    this.flightTraces = const <FlightTrace>[],
    this.pickedImpactTime,
  });

  final AutoTrackStatus status;
  // 분석 중일 때의 단계·진행률(앞으로만)·시작 시각
  final AnalysisProgress progress;
  // 화면 밖 분석이 차례를 기다리면 앞에 남은 분석 수, 시작한 뒤에는 null
  final int? waitingAheadCount;
  // 화면 밖 분석 중일 때 이 영상 뒤에 남은 분석 수
  final int remainingJobCount;
  // failed일 때만
  final FailureReason? failureReason;
  // 분석 중에 먼저 나온 확정 타구 (#314, analyzing일 때만 뜻이 있음)
  final List<AutoTrackCandidate> draftShots;
  // 적용을 기다리는 확인된 타구 (awaitingApply일 때만)
  final List<AutoTrackCandidate> confirmedShots;
  // 스크러버에 표시해 두는 후보 (시간순)
  final List<AutoTrackCandidate> possibleShots;
  // 사용자가 눌러 보고 있는 후보 (없으면 null)
  final int? selectedPossibleIndex;
  final AutoTrackNotice notice;
  // 알림에 넣을 개수 (타구 수 또는 후보 수)
  final int noticeCount;
  // 분석할 영상이 지정돼 다시 분석할 수 있는지
  final bool canAnalyze;
  // 마지막 분석의 타구·후보별 추적 기록 (디버그 표시, 새 분석을 시작하면 비움)
  final List<FlightTrace> flightTraces;
  // 고른 타격 순간 분석이면 그 시각 (#313, 분석 중·결과까지 유지, 전체 분석·대기열 표시면 null)
  final Duration? pickedImpactTime;

  /// 고른 타격 순간 앞뒤를 분석하는 중 (편집 화면 안, 닫으면 멈춤)
  bool get isAnalyzingPickedImpact =>
      status == AutoTrackStatus.analyzing && pickedImpactTime != null;

  /// 자동 감지가 분석 중이거나 결과(확정·후보)를 쥐고 있어 수동 안내가 필요 없는 상태
  bool get hasAutomaticGuidance =>
      status == AutoTrackStatus.analyzing ||
      status == AutoTrackStatus.awaitingApply ||
      possibleShots.isNotEmpty;

  AutoTrackCandidate? get selectedPossible {
    final int? possibleIndex = selectedPossibleIndex;
    return possibleIndex != null && possibleIndex < possibleShots.length
        ? possibleShots[possibleIndex]
        : null;
  }

  AutoTrackState copyWith({
    AutoTrackStatus? status,
    AnalysisProgress? progress,
    int? Function()? waitingAheadCount,
    int? remainingJobCount,
    FailureReason? Function()? failureReason,
    List<AutoTrackCandidate>? draftShots,
    List<AutoTrackCandidate>? confirmedShots,
    List<AutoTrackCandidate>? possibleShots,
    int? Function()? selectedPossibleIndex,
    AutoTrackNotice? notice,
    int? noticeCount,
    bool? canAnalyze,
    List<FlightTrace>? flightTraces,
    Duration? Function()? pickedImpactTime,
  }) {
    return AutoTrackState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      waitingAheadCount: waitingAheadCount != null
          ? waitingAheadCount()
          : this.waitingAheadCount,
      remainingJobCount: remainingJobCount ?? this.remainingJobCount,
      failureReason: failureReason != null
          ? failureReason()
          : this.failureReason,
      draftShots: draftShots ?? this.draftShots,
      confirmedShots: confirmedShots ?? this.confirmedShots,
      possibleShots: possibleShots ?? this.possibleShots,
      selectedPossibleIndex: selectedPossibleIndex != null
          ? selectedPossibleIndex()
          : this.selectedPossibleIndex,
      notice: notice ?? this.notice,
      noticeCount: noticeCount ?? this.noticeCount,
      canAnalyze: canAnalyze ?? this.canAnalyze,
      flightTraces: flightTraces ?? this.flightTraces,
      pickedImpactTime: pickedImpactTime != null
          ? pickedImpactTime()
          : this.pickedImpactTime,
    );
  }
}
