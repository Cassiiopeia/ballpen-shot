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
/// 계획을 넘긴 구간: 뒤 구간 몫을 빌려 계속 움직이고, 다음 구간부터 남은 몫을 눌러 담음 (#381)
/// 남은 시간: 작업 구간 안은 구간 실측 속도, 그 외는 전체 평균 속도 (단계 속도 비율이 기기마다 달라서, #211), 진행률 5%·3초 전에는 null
class AutoTrackProgressMeter {
  // elapsedMilliseconds: 시험용 시계 (없으면 만든 때부터 잰 시간)
  AutoTrackProgressMeter({int Function()? elapsedMilliseconds})
    : _elapsedMillisecondsOverride = elapsedMilliseconds;

  // 남은 시간을 내기 시작하는 진행률·경과 (그 전은 속도가 흔들림)
  static const double minimumEstimateFraction = 0.05;
  static const int minimumEstimateMilliseconds = 3000;
  // 새 추정을 반영하는 비율 (0..1, 작을수록 천천히 따라감)
  static const double remainingSmoothingWeight = 0.3;
  // 계획 안에서는 구간 끝 직전까지만 참 (다음 구간 시작 때 넘어감)
  static const double workSpanCeilingShare = 0.98;
  // 계획을 넘긴 작업이 빌려 쓸 수 있는 상한: 구간 끝에서 100% 까지 남은 몫의 절반
  static const double overrunBorrowShare = 0.5;
  // 구간 실측 속도를 쓰기 시작하는 끝난 작업량 (컬러 읽기 4장 묶음 x 2 + 추론 4회, 그 전은 첫 묶음 지연에 흔들림)
  static const int minimumWorkSpanSampleUnits = 12;

  final int Function()? _elapsedMillisecondsOverride;
  final Stopwatch _watch = Stopwatch()..start();
  double _fraction = 0;
  AutoTrackStage _stage = AutoTrackStage.readingSound;
  ({double start, double end, int planned})? _workSpan;
  int _workSpanStartedAtMilliseconds = 0;
  int _completedUnits = 0;
  // 앞 구간이 끝을 넘긴 뒤 남은 진행률을 눌러 담는 비율 (1 = 그대로)
  double _remainingScale = 1;
  Duration? _remaining;
  int _remainingAtMilliseconds = 0;

  /// 단계·진행률 보고 > 새 신호 (진행률은 이전보다 작아지지 않음)
  AutoTrackProgressEstimate accept(AutoTrackStage stage, double fraction) =>
      _advanceTo(stage, _scaled(fraction.clamp(0.0, 1.0)));

  AutoTrackProgressEstimate _advanceTo(AutoTrackStage stage, double fraction) {
    _stage = stage;
    _fraction = math.max(_fraction, fraction);
    return _estimate();
  }

  /// 작업 구간 시작: [start, end] 를 plannedUnits 작업으로 나눔 > 시작점 신호
  AutoTrackProgressEstimate beginWork(
    AutoTrackStage stage, {
    required double start,
    required double end,
    required int plannedUnits,
  }) {
    _squeezeAfterOverrun(start);
    _workSpan = (
      start: _scaled(start),
      end: _scaled(end),
      planned: math.max(1, plannedUnits),
    );
    _workSpanStartedAtMilliseconds = _nowMilliseconds();
    _completedUnits = 0;
    return _advanceTo(stage, _workSpan!.start);
  }

  /// 앞 구간이 새 구간 시작을 넘어선 경우: 남은 진행률 전체를 지금 진행률..100% 로 눌러 담음
  void _squeezeAfterOverrun(double start) {
    final ({double start, double end, int planned})? span = _workSpan;
    if (span == null || _completedUnits <= span.planned || start >= 1) return;
    if (_fraction > _scaled(start)) {
      _remainingScale = (1 - _fraction) / (1 - start);
    }
  }

  /// 구간 계획의 진행률 > 눌러 담은 진행률
  double _scaled(double fraction) =>
      _remainingScale == 1 ? fraction : 1 - (1 - fraction) * _remainingScale;

  /// 작업 units 개 끝 > 구간 안 진행률 신호 (구간이 없으면 진행률 그대로)
  AutoTrackProgressEstimate completeWork(int units) {
    final ({double start, double end, int planned})? span = _workSpan;
    if (span == null) return _estimate();
    _completedUnits += units;
    return _advanceTo(_stage, _fractionWithin(span));
  }

  /// 계획 안: 끝난/계획 비율 (상한 있음). 계획 초과: 상한 지점에서 빌린 몫 끝으로 갈수록 느리게 (멈추지 않음)
  double _fractionWithin(({double start, double end, int planned}) span) {
    final double width = span.end - span.start;
    if (_completedUnits <= span.planned) {
      return span.start +
          width *
              math.min(workSpanCeilingShare, _completedUnits / span.planned);
    }
    final double reached = span.start + width * workSpanCeilingShare;
    final double limit =
        span.end + math.min(width, (1 - span.end) * overrunBorrowShare);
    return limit - (limit - reached) * span.planned / _completedUnits;
  }

  AutoTrackProgressEstimate _estimate() => AutoTrackProgressEstimate(
    stage: _stage,
    fraction: _fraction,
    remaining: _updateRemaining(),
    completedUnits: _workSpan == null ? 0 : _completedUnits,
    plannedUnits: _workSpan?.planned ?? 0,
  );

  /// 새 추정 > 남은 시간 (이전 추정은 경과만큼 줄인 뒤 새 추정 쪽으로 일부만 이동)
  Duration? _updateRemaining() {
    final int now = _nowMilliseconds();
    if (_fraction >= 1) return _remaining = Duration.zero;
    if (_fraction < minimumEstimateFraction ||
        now < minimumEstimateMilliseconds) {
      return null;
    }
    final double rawMilliseconds = _computeRawRemainingMilliseconds(now);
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

  /// 새 추정(ms): 작업 구간 안·표본 충분 > 구간 실측 속도, 그 외 > 전체 평균 속도
  /// 구간 뒤 몫은 전체 평균 속도 (계획을 넘긴 작업은 남은 작업 0 으로 봄)
  double _computeRawRemainingMilliseconds(int now) {
    final double millisecondsPerFraction = now / _fraction;
    final ({double start, double end, int planned})? span = _workSpan;
    if (span == null ||
        _fraction >= span.end ||
        _completedUnits < minimumWorkSpanSampleUnits) {
      return millisecondsPerFraction * (1 - _fraction);
    }
    final double millisecondsPerUnit =
        (now - _workSpanStartedAtMilliseconds) / _completedUnits;
    final int remainingUnits = math.max(0, span.planned - _completedUnits);
    return remainingUnits * millisecondsPerUnit +
        millisecondsPerFraction * (1 - span.end);
  }

  /// 시험용 시계 또는 만든 때부터 잰 시간 (ms)
  int _nowMilliseconds() =>
      _elapsedMillisecondsOverride?.call() ?? _watch.elapsedMilliseconds;
}
