import 'dart:async';

import 'package:ballpen_shot/features/auto_track/application/analysis_device_trace.dart';
import 'package:ballpen_shot/features/auto_track/application/zero_shot_trace.dart';
import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_hold_gate.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_progress_meter.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier_table.dart';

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

/// 메모리가 멈춤 한도까지 돌아오지 않아 분석을 멈춤 (#471)
class AutoTrackOutOfMemoryException implements Exception {
  const AutoTrackOutOfMemoryException();
}

/// 분석 예외 > 실패 사유 (분석이 스스로 끝내지 못한 경우는 incompleteOperation)
abstract final class AutoTrackFailureClassifier {
  static FailureReason classify(Object error) => switch (error) {
    AutoTrackFailedException() => FailureReason.incompleteOperation,
    AutoTrackOutOfMemoryException() => FailureReason.lowMemory,
    _ => FailureReasonClassifier.classify(error),
  };
}

/// 분석 한 번의 실행 상태: 취소 신호, 진행률 보고(줄지 않음, 작업 구간 단위), 남은 시간 추정, 초안 타구, 단계별 소요 시간, 시간 제한 걸린 대기
class AutoTrackRun {
  AutoTrackRun({
    this.onProgress,
    this.onProgressEstimate,
    this.onDraftShot,
    this.isLowMemoryRetry = false,
    @visibleForTesting Duration Function()? readElapsed,
  }) : _readElapsed = readElapsed;

  // 분석 전체 시간 상한의 바닥: 가장 오래 걸린 정상 분석(29초 영상, 가장 정확하게, S10e 1595초)의 3배 이상 (#381)
  static const Duration minimumOverallTimeLimit = Duration(minutes: 90);
  // 긴 영상의 상한: 영상 1초당 분석 시간 상한 (초), 같은 기기 실측 55초/영상초의 3배 이상
  static const int timeLimitSecondsPerVideoSecond = 200;
  // 상한에 더하는 시간은 확인 사이 간격당 이만큼까지: 앱이 멈춰 있던 시간(백그라운드, 메모리 대기)은 분석 시간이 아님
  static const Duration maximumCountedGap = Duration(minutes: 3);

  /// 직전 실행이 메모리 부족으로 거듭 꺼져 다시 하는 마지막 시도 (#281): 메모리 예산 low 로 시작, 선택 단계(끊긴 비행 잇기) 끔
  final bool isLowMemoryRetry;

  // 단계와 전체 진행률(0..1) 보고
  final void Function(AutoTrackStage stage, double progress)? onProgress;
  // 진행률 + 남은 시간 추정 + 작업량 (#166, 화면 표시용)
  final void Function(AutoTrackProgressEstimate estimate)? onProgressEstimate;
  // 분석 중에 먼저 내보내는 확정 타구 (#314, 다듬기 전 초안)
  final void Function(AutoTrackCandidate draftShot)? onDraftShot;
  final Stopwatch _runWatch = Stopwatch()..start();
  final Duration Function()? _readElapsed;
  Duration _overallTimeLimit = minimumOverallTimeLimit;
  Duration _activeTime = Duration.zero;
  Duration _lastCheckedAt = Duration.zero;
  // 시간 초과 기록에 남기는 진행 중 단계 이름
  String _currentStageName = 'start';
  final Map<String, int> stageMilliseconds = <String, int>{};
  // 기기 상태 기록 (분석 시작 시 서비스가 연결, null 이면 기록 안 함)
  AnalysisDeviceTrace? deviceTrace;
  final Completer<void> _cancelSignal = Completer<void>();
  // 기다리는 중인 읽기의 취소 처리 (읽기가 끝나면 바로 빠짐: 취소 신호에 리스너를 쌓으면 읽은 프레임이 분석 끝까지 남음, #223)
  final Set<void Function()> _pendingCancelHandlers = <void Function()>{};
  // 시험용: 아직 끝나지 않은 guard 수 (끝난 읽기가 남아 있지 않은지 확인)
  @visibleForTesting
  int get pendingGuardCount => _pendingCancelHandlers.length;
  final AutoTrackProgressMeter _progressMeter = AutoTrackProgressMeter();
  // 메모리 예산 등급 값 읽기 (#223, 분석 중 등급이 내려가면 다음 읽기부터 반영, 기본 = 예산 관리 없음)
  MemoryBudgetTierSettings Function() _readMemoryBudgetSettings = () =>
      MemoryBudgetTierTable.unmanagedSettings;

  /// 지금 등급 값 (속도·메모리 값만, 판정 결과는 바꾸지 않음)
  MemoryBudgetTierSettings get memoryBudgetSettings =>
      _readMemoryBudgetSettings();

  final ZeroShotTrace zeroShotTrace = ZeroShotTrace();

  /// 메모리 예산 연결 (분석 시작 시 서비스가 한 번)
  void useMemoryBudget(MemoryBudgetTierSettings Function() readSettings) =>
      _readMemoryBudgetSettings = readSettings;

  // 메모리 바닥 멈춤 연결 (#471): 멈춤 중인지, 이어 갈 때까지 기다리기 (기본 = 멈춤 없음)
  bool Function() _isMemoryPaused = () => false;
  Future<void> Function() _waitForMemory = () => Future<void>.value();
  // 멈춤 중 반환 가능한 자원 비우기 (다음 사용 때 다시 만들어짐)
  Future<void> Function() _releaseMemory = () => Future<void>.value();

  // 멈춤 한도를 넘겨 거절된 읽기가 있음 (선택 단계가 예외를 삼켜도 분석은 실패로 끝냄)
  bool _isStoppedForMemory = false;
  bool get isStoppedForMemory => _isStoppedForMemory;

  /// 메모리 바닥 멈춤 연결 (분석 시작 시 서비스가 한 번)
  void useMemoryPauseGate({
    required bool Function() isPaused,
    required Future<void> Function() waitUntilResumed,
    Future<void> Function()? releaseMemory,
  }) {
    if (releaseMemory != null) _releaseMemory = releaseMemory;
    _isMemoryPaused = isPaused;
    _waitForMemory = waitUntilResumed;
  }

  // 멈춤·세움으로 기다린 시간 (겹친 읽기는 한 번만): 분석 속도 기록에서 뺌
  final Stopwatch _pausedWatch = Stopwatch();
  int _pausedReadCount = 0;
  int get pausedMilliseconds => _pausedWatch.elapsedMilliseconds;

  /// 앱 밖에서 이어 갈 수 없을 때 분석을 세우는 문 (#556)
  final AnalysisHoldGate holdGate = AnalysisHoldGate();

  // 다음 읽기를 미뤄야 하는지: 메모리 바닥 멈춤 또는 세움
  bool get _shouldDelayReads => _isMemoryPaused() || holdGate.isHeld;

  /// 영상 길이에 맞춘 전체 시간 상한 (영상 정보를 읽은 뒤 서비스가 한 번)
  void useVideoDuration(double videoDurationSeconds) {
    final Duration scaled = Duration(
      seconds: (videoDurationSeconds * timeLimitSecondsPerVideoSecond).ceil(),
    );
    if (scaled > _overallTimeLimit) _overallTimeLimit = scaled;
  }

  /// 분석한 시간 누적 > 상한을 넘었으면 실패 사유, 아니면 null
  AutoTrackFailedException? _checkOverallTimeLimit() {
    final Duration now = _readElapsed?.call() ?? _runWatch.elapsed;
    final Duration gap = now - _lastCheckedAt;
    _lastCheckedAt = now;
    _activeTime += gap > maximumCountedGap ? maximumCountedGap : gap;
    if (_activeTime <= _overallTimeLimit) return null;
    return AutoTrackFailedException(
      'time limit ${_overallTimeLimit.inMinutes}m exceeded at stage $_currentStageName',
    );
  }

  bool get isCancelled => _cancelSignal.isCompleted;

  /// 취소: 대기 중인 읽기도 바로 풀려 다음 단계로 가지 않음
  void cancel() {
    if (_cancelSignal.isCompleted) return;
    _cancelSignal.complete();
    for (final void Function() handler in List<void Function()>.of(
      _pendingCancelHandlers,
    )) {
      handler();
    }
    _pendingCancelHandlers.clear();
  }

  void throwIfCancelled() {
    if (isCancelled) throw const AutoTrackCancelledException();
  }

  /// 초안 타구 내보내기 + 첫 초안까지 걸린 시간 기록 (stage ms 의 firstDraft)
  void publishDraftShot(AutoTrackCandidate draftShot) {
    if (isCancelled) return;
    stageMilliseconds.putIfAbsent(
      'firstDraft',
      () => _runWatch.elapsedMilliseconds,
    );
    onDraftShot?.call(draftShot);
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

  /// 읽기 하나를 기다림: 취소되면 즉시 중단, 시간 제한을 넘으면 실패 (먼저 온 쪽 하나만 전달)
  /// 끝나면 취소 처리를 빼서 읽은 결과를 붙잡지 않음 (best 전체 탐색에서 읽기마다 프레임이 쌓이던 원인, #223)
  Future<T> guard<T>(Future<T> pending, Duration timeout) {
    throwIfCancelled();
    final AutoTrackFailedException? overTime = _checkOverallTimeLimit();
    if (overTime != null) {
      // 이미 시작한 읽기의 결과·오류는 버림
      pending.then<void>((_) {}, onError: (Object _) {});
      return Future<T>.error(overTime);
    }
    if (_shouldDelayReads) return _guardAfterPause(pending, timeout);
    final Completer<T> guarded = Completer<T>();
    void onCancelled() {
      if (!guarded.isCompleted) {
        guarded.completeError(const AutoTrackCancelledException());
      }
    }

    _pendingCancelHandlers.add(onCancelled);
    pending
        .timeout(
          timeout,
          onTimeout: () => throw AutoTrackFailedException(
            'timed out after ${timeout.inSeconds}s',
          ),
        )
        .then<void>(
          (T value) {
            _pendingCancelHandlers.remove(onCancelled);
            if (!guarded.isCompleted) guarded.complete(value);
          },
          onError: (Object error, StackTrace stackTrace) {
            _pendingCancelHandlers.remove(onCancelled);
            if (!guarded.isCompleted) guarded.completeError(error, stackTrace);
          },
        );
    return guarded.future;
  }

  /// 분석 전체 대기: 취소 뒤 grace 안에 끝나지 않으면 버리고 취소로 끝냄
  /// 답이 오지 않는 네이티브 호출(추론 등)이 다음 분석을 막지 않게 함
  Future<T> abandonAfterCancel<T>(Future<T> analysis, Duration grace) {
    final Completer<T> settled = Completer<T>();
    Timer? abandonTimer;
    unawaited(
      _cancelSignal.future.then((_) {
        if (settled.isCompleted) return;
        abandonTimer = Timer(grace, () {
          if (!settled.isCompleted) {
            settled.completeError(const AutoTrackCancelledException());
          }
        });
      }),
    );
    analysis.then<void>(
      (T result) {
        abandonTimer?.cancel();
        if (!settled.isCompleted) settled.complete(result);
      },
      onError: (Object error, StackTrace stackTrace) {
        abandonTimer?.cancel();
        if (!settled.isCompleted) settled.completeError(error, stackTrace);
      },
    );
    return settled.future;
  }

  /// 멈춤·세움 중이면 이어 갈 때까지 기다린 뒤 읽기 대기 (시간 제한은 이어 간 뒤부터, 취소되면 바로 중단)
  Future<T> _guardAfterPause<T>(Future<T> pending, Duration timeout) async {
    // 기다리는 동안 먼저 끝나는 읽기의 오류가 처리되지 않은 오류로 번지지 않게
    unawaited(pending.then<void>((_) {}, onError: (Object _) {}));
    // 진행 중 읽기가 끝난 뒤 비움 (먼저 비우면 그 읽기가 디코더를 다시 엶)
    await Future.any<void>(<Future<void>>[
      _releaseAfterRead(pending, timeout),
      _cancelSignal.future,
    ]);
    await _waitUntilNotPaused();
    return guard(pending, timeout);
  }

  /// 세움·메모리 멈춤이 풀리길 기다림 (취소되면 바로 빠짐), 기다린 시간은 따로 셈
  Future<void> _waitUntilNotPaused() async {
    final bool isDelayed = _shouldDelayReads;
    if (isDelayed && _pausedReadCount++ == 0) _pausedWatch.start();
    try {
      await Future.any<void>(<Future<void>>[
        holdGate.waitUntilReleased(),
        _cancelSignal.future,
      ]);
      try {
        await Future.any<void>(<Future<void>>[
          _waitForMemory(),
          _cancelSignal.future,
        ]);
      } on AutoTrackOutOfMemoryException {
        _isStoppedForMemory = true;
        rethrow;
      }
    } finally {
      if (isDelayed && --_pausedReadCount == 0) _pausedWatch.stop();
    }
  }

  /// 읽기가 끝나길 기다린 뒤 아직 멈춤이면 자원 비우기 (실패해도 멈춤 흐름은 그대로)
  Future<void> _releaseAfterRead<T>(Future<T> pending, Duration timeout) async {
    try {
      await pending.timeout(timeout);
    } catch (_) {
      // 읽기 오류는 이어 간 뒤 guard 가 전달
    }
    if (!_shouldDelayReads || isCancelled) return;
    try {
      await _releaseMemory();
    } catch (error) {
      AppLogger.warning('memory pause', 'release failed', error: error);
    }
  }

  /// 단계 실행 시간 누적 (취소됐으면 시작하지 않음)
  Future<T> timeStage<T>(
    String stageName,
    Future<T> Function() runStage,
  ) async {
    throwIfCancelled();
    final int? cpuAtStart = await deviceTrace?.sample();
    throwIfCancelled();
    final Stopwatch stageWatch = Stopwatch()..start();
    _currentStageName = stageName;
    AnalysisTrace.stageStarted(stageName);
    try {
      return await runStage();
    } finally {
      stageMilliseconds[stageName] =
          (stageMilliseconds[stageName] ?? 0) + stageWatch.elapsedMilliseconds;
      AnalysisTrace.stageFinished(stageName, stageWatch.elapsedMilliseconds);
      // 취소된 분석은 읽기를 기다리지 않음
      if (!isCancelled) await deviceTrace?.finishStage(stageName, cpuAtStart);
    }
  }
}
