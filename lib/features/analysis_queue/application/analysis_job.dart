import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_log.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_judgement.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';

/// 대기열 영상 상태: waiting 대기, analyzing 분석 중, finished 분석 끝, failed 분석 실패
enum AnalysisJobStatus { waiting, analyzing, finished, failed }

/// 끝난 영상의 결과 요약: foundShots 타구 찾음, foundPossibles 후보만 찾음, notFound 못 찾음
enum AnalysisJobOutcome { foundShots, foundPossibles, notFound }

/// 분석 대기열의 영상 한 건: 상태, 분석 중 단계·진행률·초안 타구, 끝난 뒤 결과
@immutable
class AnalysisJob {
  const AnalysisJob({
    required this.id,
    required this.videoPath,
    this.shotId,
    this.batchNumber = 0,
    this.status = AnalysisJobStatus.waiting,
    this.progress = AnalysisProgress.notStarted,
    this.draftShots = const <AutoTrackCandidate>[],
    this.autoTrackResult,
    this.methodSettings,
    this.failureReason,
    this.isResumedAfterPause = false,
    this.isLowMemoryRetry = false,
    this.analysisRange,
  });

  final int id;
  final String videoPath;
  // 결과를 받을 샷의 id (샷으로 저장하지 못한 영상은 null > 분석 현황 패널에 표시)
  final String? shotId;
  // 함께 진행 중인 묶음 번호: 대기열이 비었을 때 넣으면 새 묶음 (분석 카드 n/전체 계산)
  final int batchNumber;
  final AnalysisJobStatus status;
  // 분석 중일 때의 단계·진행률(앞으로만)·시작 시각
  final AnalysisProgress progress;
  // 분석 중에 먼저 나온 확정 타구 (#314, 저장하지 않음, 다시 시작하면 비움)
  final List<AutoTrackCandidate> draftShots;
  // finished일 때만 (편집기가 다시 분석하지 않고 그대로 씀)
  final AutoTrackResult? autoTrackResult;
  // finished일 때만: 실제로 쓴 분석 방식 (샷 정보 보기 기록용)
  final AnalysisMethodSettings? methodSettings;
  // failed일 때만
  final FailureReason? failureReason;
  // 앱 밖에서 이어 가지 못해 멈췄다 다시 시작한 작업 (시도 횟수를 다시 세지 않음, #152)
  final bool isResumedAfterPause;
  // 메모리 부족으로 거듭 꺼진 샷의 마지막 시도 (#281): 낮은 메모리 설정, 선택 단계 끔
  final bool isLowMemoryRetry;
  // 분석할 영상 구간, 원본 영상 기준 (null 이면 전체, #738)
  final AnalysisRange? analysisRange;

  bool get isActive =>
      status == AnalysisJobStatus.waiting ||
      status == AnalysisJobStatus.analyzing;

  /// 끝남·실패 작업의 판단값 (분석이 끝날 때 남긴 같은 영상의 가장 최근 기록, 그 외 상태는 null)
  AnalysisJudgement? get analysisJudgement =>
      isActive ? null : AnalysisJudgementLog.findLatestFor(videoPath);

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

  /// 진단용 요약 (자동 전송 debug.json, 영상 경로·결과 제외): id, 상태, 샷 유무, 묶음, 단계·진행, 실패 사유, 멈춤 뒤 재시작
  Map<String, Object?> toDiagnosticJson() => <String, Object?>{
    'id': id,
    'status': status.name,
    'hasShot': shotId != null,
    'batchNumber': batchNumber,
    'stage': progress.stage.name,
    'fraction': progress.fraction,
    'failureReason': failureReason?.name,
    'isResumedAfterPause': isResumedAfterPause,
  };

  AnalysisJob copyWith({
    AnalysisJobStatus? status,
    AnalysisProgress? progress,
    List<AutoTrackCandidate>? draftShots,
    AutoTrackResult? autoTrackResult,
    AnalysisMethodSettings? methodSettings,
    FailureReason? failureReason,
    bool? isResumedAfterPause,
  }) {
    return AnalysisJob(
      id: id,
      videoPath: videoPath,
      shotId: shotId,
      batchNumber: batchNumber,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      draftShots: draftShots ?? this.draftShots,
      autoTrackResult: autoTrackResult ?? this.autoTrackResult,
      methodSettings: methodSettings ?? this.methodSettings,
      failureReason: failureReason ?? this.failureReason,
      isResumedAfterPause: isResumedAfterPause ?? this.isResumedAfterPause,
      isLowMemoryRetry: isLowMemoryRetry,
      analysisRange: analysisRange,
    );
  }
}
