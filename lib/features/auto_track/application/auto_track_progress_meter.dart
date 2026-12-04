import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';

/// 진행 신호 한 번 (#166): 단계, 진행률(0..1, 줄지 않음), 남은 시간 추정(모르면 null), 지금 작업 구간의 끝난·계획 작업량
@immutable
class AutoTrackProgressEstimate {
  const AutoTrackProgressEstimate({
    required this.stage,
    required this.fraction,
    required this.remaining,
    required this.completedUnits,
    required this.plannedUnits,
  });

  final AutoTrackStage stage;
  final double fraction;
  final Duration? remaining;
  // 작업 단위 = 프레임 읽기 1장 또는 모델 추론 1회 (구간 밖이면 0)
  final int completedUnits;
  final int plannedUnits;
}

/// 진행률·남은 시간 계산: 줄지 않는 진행률, 작업 구간 [시작, 끝] 을 끝난/계획 작업량으로 채움, 지금까지 속도로 남은 시간
/// 남은 시간 = 경과 x (1 - 진행률) / 진행률 을 부드럽게 (사이에는 경과만큼 줄어듦), 진행률 5%·3초 전에는 null
class AutoTrackProgressMeter {
  // elapsedMilliseconds: 시험용 시계 (없으면 만든 때부터 잰 시간)
  AutoTrackProgressMeter({int Function()? elapsedMilliseconds})
    : _elapsedMillisecondsOverride = elapsedMilliseconds;

  // 남은 시간을 내기 시작하는 진행률·경과 (그 전은 속도가 흔들림)
  static const double minimumEstimateFraction = 0.05;
  static const int minimumEstimateMilliseconds = 3000;
  // 새 추정을 반영하는 비율 (0..1, 작을수록 천천히 따라감)
  static const double remainingSmoothingWeight = 0.3;
  // 구간 안에서 계획을 넘어도 구간 끝 직전에서 멈춤 (다음 구간 시작 때 넘어감)
  static const double workSpanCeilingShare = 0.98;

  final int Function()? _elapsedMillisecondsOverride;
  final Stopwatch _watch = Stopwatch()..start();
  double _fraction = 0;
  AutoTrackStage _stage = AutoTrackStage.readingSound;
  ({double start, double end, int planned})? _workSpan;
  int _completedUnits = 0;
  Duration? _remaining;
  int _remainingAtMilliseconds = 0;

  /// 단계·진행률 보고 > 새 신호 (진행률은 이전보다 작아지지 않음)
  AutoTrackProgressEstimate accept(AutoTrackStage stage, double fraction) {
    _stage = stage;
    _fraction = math.max(_fraction, fraction.clamp(0.0, 1.0));
    return _estimate();
  }

  /// 작업 구간 시작: [start, end] 를 plannedUnits 작업으로 나눔 > 시작점 신호
  AutoTrackProgressEstimate beginWork(
    AutoTrackStage stage, {
    required double start,
    required double end,
    required int plannedUnits,
  }) {
    _workSpan = (start: start, end: end, planned: math.max(1, plannedUnits));
    _completedUnits = 0;
    return accept(stage, start);
  }

  /// 작업 units 개 끝 > 구간 안 진행률 신호 (구간이 없으면 진행률 그대로)
  AutoTrackProgressEstimate completeWork(int units) {
    final ({double start, double end, int planned})? span = _workSpan;
    if (span == null) return _estimate();
    _completedUnits += units;
    final double share = math.min(
      workSpanCeilingShare,
      _completedUnits / span.planned,
    );
    return accept(_stage, span.start + (span.end - span.start) * share);
  }

  AutoTrackProgressEstimate _estimate() => AutoTrackProgressEstimate(
    stage: _stage,
    fraction: _fraction,
    remaining: _updateRemaining(),
    completedUnits: _workSpan == null ? 0 : _completedUnits,
    plannedUnits: _workSpan?.planned ?? 0,
  );

  /// 지금까지 속도 > 남은 시간 (이전 추정은 경과만큼 줄인 뒤 새 추정 쪽으로 일부만 이동)
  Duration? _updateRemaining() {
    final int now =
        _elapsedMillisecondsOverride?.call() ?? _watch.elapsedMilliseconds;
    if (_fraction >= 1) return _remaining = Duration.zero;
    if (_fraction < minimumEstimateFraction ||
        now < minimumEstimateMilliseconds) {
      return null;
    }
    final double rawMilliseconds = now * (1 - _fraction) / _fraction;
    final Duration? previous = _remaining;
    double nextMilliseconds = rawMilliseconds;
    if (previous != null) {
      final double decayed = math.max(
        0,
        (previous.inMilliseconds - (now - _remainingAtMilliseconds)).toDouble(),
      );
      nextMilliseconds =
          decayed + (rawMilliseconds - decayed) * remainingSmoothingWeight;
    }
    _remainingAtMilliseconds = now;
    return _remaining = Duration(milliseconds: nextMilliseconds.round());
  }
}
