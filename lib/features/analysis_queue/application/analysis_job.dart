import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';

/// 대기열 영상 상태: waiting 대기, analyzing 분석 중, finished 분석 끝, failed 분석 실패
enum AnalysisJobStatus { waiting, analyzing, finished, failed }

/// 끝난 영상의 결과 요약: foundShots 타구 찾음, foundPossibles 후보만 찾음, notFound 못 찾음
enum AnalysisJobOutcome { foundShots, foundPossibles, notFound }

/// 분석 대기열의 영상 한 건: 상태, 분석 중 단계·진행률, 끝난 뒤 결과
@immutable
class AnalysisJob {
  const AnalysisJob({
    required this.id,
    required this.videoPath,
    this.shotId,
    this.batchNumber = 0,
    this.status = AnalysisJobStatus.waiting,
    this.stage = AutoTrackStage.readingSound,
    this.progress = 0,
    this.remainingEstimate,
    this.autoTrackResult,
    this.failureReason,
    this.isResumedAfterPause = false,
  });

  final int id;
  final String videoPath;
  // 결과를 받을 샷의 id (샷으로 저장하지 못한 영상은 null > 분석 현황 패널에 표시)
  final String? shotId;
  // 함께 진행 중인 묶음 번호: 대기열이 비었을 때 넣으면 새 묶음 (분석 줄 n/전체 계산)
  final int batchNumber;
  final AnalysisJobStatus status;
  // 분석 중일 때의 세부 단계와 진행률(0..1)
  final AutoTrackStage stage;
  final double progress;
  // 분석 중 남은 시간 추정 (지금까지 처리 속도 기준, 초반·분석 중이 아니면 null, #166)
  final Duration? remainingEstimate;
  // finished일 때만 (편집기가 다시 분석하지 않고 그대로 씀)
  final AutoTrackResult? autoTrackResult;
  // failed일 때만
  final FailureReason? failureReason;
  // 앱 밖에서 이어 가지 못해 멈췄다 다시 시작한 작업 (시도 횟수를 다시 세지 않음, #152)
  final bool isResumedAfterPause;

  bool get isActive =>
      status == AnalysisJobStatus.waiting ||
      status == AnalysisJobStatus.analyzing;

  /// 파일 이름 (경로 구분자 뒤)
  String get fileName => videoPath.split(RegExp(r'[\\/]')).last;

  /// 끝난 영상의 결과 요약 (끝나지 않았으면 null)
  AnalysisJobOutcome? get outcome {
    final AutoTrackResult? autoTrackResult = this.autoTrackResult;
    if (status != AnalysisJobStatus.finished || autoTrackResult == null) {
      return null;
    }
    if (autoTrackResult.confirmedShots.isNotEmpty) {
      return AnalysisJobOutcome.foundShots;
    }
    return autoTrackResult.possibleShots.isNotEmpty
        ? AnalysisJobOutcome.foundPossibles
        : AnalysisJobOutcome.notFound;
  }

  AnalysisJob copyWith({
    AnalysisJobStatus? status,
    AutoTrackStage? stage,
    double? progress,
    Duration? Function()? remainingEstimate,
    AutoTrackResult? autoTrackResult,
    FailureReason? failureReason,
    bool? isResumedAfterPause,
  }) {
    return AnalysisJob(
      id: id,
      videoPath: videoPath,
      shotId: shotId,
      batchNumber: batchNumber,
      status: status ?? this.status,
      stage: stage ?? this.stage,
      progress: progress ?? this.progress,
      remainingEstimate: remainingEstimate != null
          ? remainingEstimate()
          : this.remainingEstimate,
      autoTrackResult: autoTrackResult ?? this.autoTrackResult,
      failureReason: failureReason ?? this.failureReason,
      isResumedAfterPause: isResumedAfterPause ?? this.isResumedAfterPause,
    );
  }
}
