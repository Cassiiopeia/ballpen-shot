import 'dart:async';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_progress_meter.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';

// 자동 감지 분석 단계 공통 로그 접두사
const String autoTrackAnalyzeLogTag = 'auto track analyze';

/// 분석 단계: readingSound 소리 분석, findingBall 공·임팩트 구간 찾기, confirmingImpact 타격 순간 확인, buildingTrajectory 궤적·카메라 움직임 계산
enum AutoTrackStage {
  readingSound,
  findingBall,
  confirmingImpact,
  buildingTrajectory,
}

/// 취소로 분석이 중단됨
class AutoTrackCancelledException implements Exception {
  const AutoTrackCancelledException();
}

/// 분석을 끝낼 수 없음 (영상 정보·프레임 읽기 실패나 시간 초과)
class AutoTrackFailedException implements Exception {
  const AutoTrackFailedException(this.reason);

  final String reason;

  @override
  String toString() => 'AutoTrackFailedException: $reason';
}

/// 분석 예외 > 실패 사유 (분석이 스스로 끝내지 못한 경우는 incompleteOperation)
abstract final class AutoTrackFailureClassifier {
  static FailureReason classify(Object error) =>
      error is AutoTrackFailedException
      ? FailureReason.incompleteOperation
      : FailureReasonClassifier.classify(error);
}

/// 분석 한 번의 실행 상태: 취소 신호, 진행률 보고(줄지 않음, 작업 구간 단위), 남은 시간 추정, 단계별 소요 시간, 시간 제한 걸린 대기
class AutoTrackRun {
  AutoTrackRun({this.onProgress, this.onProgressEstimate});

  // 단계와 전체 진행률(0..1) 보고
  final void Function(AutoTrackStage stage, double progress)? onProgress;
  // 진행률 + 남은 시간 추정 + 작업량 (#166, 화면 표시용)
  final void Function(AutoTrackProgressEstimate estimate)? onProgressEstimate;
  final Map<String, int> stageMilliseconds = <String, int>{};
  final Completer<void> _cancelSignal = Completer<void>();
  final AutoTrackProgressMeter _progressMeter = AutoTrackProgressMeter();

  bool get isCancelled => _cancelSignal.isCompleted;

  /// 취소: 대기 중인 읽기도 바로 풀려 다음 단계로 가지 않음
  void cancel() {
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
  }

  void throwIfCancelled() {
    if (isCancelled) throw const AutoTrackCancelledException();
  }

  void report(AutoTrackStage stage, double progress) {
    if (!isCancelled) _deliver(_progressMeter.accept(stage, progress));
  }

  /// 작업 구간 시작: [start, end] 를 plannedUnits 작업(프레임 읽기·추론)으로 나눠 completeWork 마다 진행
  void beginWork(
    AutoTrackStage stage, {
    required double start,
    required double end,
    required int plannedUnits,
  }) {
    if (isCancelled) return;
    _deliver(
      _progressMeter.beginWork(
        stage,
        start: start,
        end: end,
        plannedUnits: plannedUnits,
      ),
    );
  }

  /// 작업 units 개 끝 (지금 작업 구간 안에서 진행)
  void completeWork([int units = 1]) {
    if (!isCancelled) _deliver(_progressMeter.completeWork(units));
  }

  void _deliver(AutoTrackProgressEstimate estimate) {
    onProgress?.call(estimate.stage, estimate.fraction);
    onProgressEstimate?.call(estimate);
    if (AnalysisTrace.isListening) {
      AnalysisTrace.progress((
        stageName: estimate.stage.name,
        fraction: estimate.fraction,
        remainingMilliseconds: estimate.remaining?.inMilliseconds,
        completedUnits: estimate.completedUnits,
        plannedUnits: estimate.plannedUnits,
      ));
    }
  }

  /// 읽기 하나를 기다림: 취소되면 즉시 중단, 시간 제한을 넘으면 실패
  Future<T> guard<T>(Future<T> pending, Duration timeout) {
    throwIfCancelled();
    return Future.any<T>(<Future<T>>[
      pending.timeout(
        timeout,
        onTimeout: () => throw AutoTrackFailedException(
          'timed out after ${timeout.inSeconds}s',
        ),
      ),
      _cancelSignal.future.then<T>(
        (_) => throw const AutoTrackCancelledException(),
      ),
    ]);
  }

  /// 단계 실행 시간 누적 (취소됐으면 시작하지 않음)
  Future<T> timeStage<T>(
    String stageName,
    Future<T> Function() runStage,
  ) async {
    throwIfCancelled();
    final Stopwatch stageWatch = Stopwatch()..start();
    AnalysisTrace.stageStarted(stageName);
    try {
      return await runStage();
    } finally {
      stageMilliseconds[stageName] =
          (stageMilliseconds[stageName] ?? 0) + stageWatch.elapsedMilliseconds;
      AnalysisTrace.stageFinished(stageName, stageWatch.elapsedMilliseconds);
    }
  }
}
