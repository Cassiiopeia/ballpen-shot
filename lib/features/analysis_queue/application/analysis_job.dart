import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';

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
    this.status = AnalysisJobStatus.waiting,
    this.stage = AutoTrackStage.readingSound,
    this.progress = 0,
    this.result,
  });

  final int id;
  final String videoPath;
  final AnalysisJobStatus status;
  // 분석 중일 때의 세부 단계와 진행률(0..1)
  final AutoTrackStage stage;
  final double progress;
  // finished일 때만 (편집기가 다시 분석하지 않고 그대로 씀)
  final AutoTrackResult? result;

  bool get isActive =>
      status == AnalysisJobStatus.waiting ||
      status == AnalysisJobStatus.analyzing;

  /// 파일 이름 (경로 구분자 뒤)
  String get fileName => videoPath.split(RegExp(r'[\\/]')).last;

  /// 끝난 영상의 결과 요약 (끝나지 않았으면 null)
  AnalysisJobOutcome? get outcome {
    final AutoTrackResult? result = this.result;
    if (status != AnalysisJobStatus.finished || result == null) return null;
    if (result.confirmedShots.isNotEmpty) return AnalysisJobOutcome.foundShots;
    return result.possibleShots.isNotEmpty
        ? AnalysisJobOutcome.foundPossibles
        : AnalysisJobOutcome.notFound;
  }

  AnalysisJob copyWith({
    AnalysisJobStatus? status,
    AutoTrackStage? stage,
    double? progress,
    AutoTrackResult? result,
  }) {
    return AnalysisJob(
      id: id,
      videoPath: videoPath,
      status: status ?? this.status,
      stage: stage ?? this.stage,
      progress: progress ?? this.progress,
      result: result ?? this.result,
    );
  }
}
