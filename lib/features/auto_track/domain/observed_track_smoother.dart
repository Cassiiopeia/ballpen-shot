import 'dart:math' as math;

import 'whittaker_smoother.dart';

/// 평면 위치 (긴 변 = 1인 화면 비율 좌표: 가로·세로 같은 척도)
typedef TrackPosition = ({double x, double y});

/// 평활 결과: 남긴 점의 평활 위치와 입력 순번 (첫 점은 항상 남김)
typedef SmoothedTrack = ({
  List<TrackPosition> positions,
  List<int> keptIndexes,
});

/// 관측 공 경로 평활: 점 사이 거리 매개변수 Whittaker 평활(2차 미분 벌점, 불균등 간격) > 큰 잔차 점 제외 반복
/// 세기는 사다리 중 남긴 점 잔차 RMS가 잡음 목표 이하인 가장 센 값 (잡음만큼만 벗어나고 나머지는 매끄럽게)
/// 센 평활이 실제 점(끝 휘어짐 등)을 더 빼서 목표를 맞추면 그 세기는 쓰지 않음
/// S자(잘못 잡힌 앞쪽 점 등)로 남으면 S자가 사라지는 가장 약한 세기로 다시 평활 (없거나, 마지막 점을 남기고도 선 끝이 거기서 떨어지면 그대로)
abstract final class ObservedTrackSmoother {
  // 잡음 목표: 남긴 점 잔차 RMS 상한 (긴 변 비율, 1920px 기준 2px)
  static const double noiseRmsLongSideFraction = 2 / 1920;
  // 제외 판정: 잔차가 max(하한, 중앙 잔차 x 배수)를 넘으면 제외 (하한 = 1920px 기준 8px)
  static const double outlierFloorLongSideFraction = 8 / 1920;
  static const double outlierMedianMultiplier = 4 * 1.4826;
  // 첫 점(정지 공 위치) 가중치: 선이 공에서 출발하게
  static const double firstPointWeight = 10;
  // 제외 판정을 되풀이하는 최대 횟수
  static const int outlierRounds = 3;
  // 평활 세기 사다리: 10^(-8) .. 1, 칸마다 √10배
  static const int _ladderLowestHalfExponent = -16;
  static const int _ladderHighestHalfExponent = 0;
  // S자 판정: 평활 경로 꺾임의 왼쪽 합·오른쪽 합 중 작은 쪽이 이 각(도) 이상 (공 비행은 한쪽으로만 휨)
  static const double maximumOppositeTurnDegrees = 15;
  // 꺾임 계산에서 무시하는 짧은 구간 (긴 변 비율)
  static const double _minimumSegmentLength = 1e-6;

  /// 시간순 위치(첫 점 = 공 위치) > 평활 경로. 3개 미만이면 그대로
  static SmoothedTrack smooth(List<TrackPosition> positions) {
    if (positions.length < 3) {
      return (
        positions: List<TrackPosition>.of(positions),
        keptIndexes: List<int>.generate(positions.length, (int index) => index),
      );
    }
    final SmoothedTrack withinNoise = _smoothWithinNoise(positions);
    if (!_isSCurve(withinNoise.positions)) return withinNoise;
    for (final double strength in _ladderStrengths()) {
      final SmoothedTrack candidate = _smoothRobustly(positions, strength);
      if (_isSCurve(candidate.positions)) continue;
      // 더 센 평활은 끝이 더 멀어지므로 여기서 끝냄
      return _isDetachedFromKeptEnd(positions, candidate)
          ? withinNoise
          : candidate;
    }
    return withinNoise;
  }

  /// 마지막 점을 남겼는데 선 끝이 제외 판정 하한보다 멂 (끝점을 뺀 평활은 의도한 제외라 해당 없음)
  static bool _isDetachedFromKeptEnd(
    List<TrackPosition> positions,
    SmoothedTrack track,
  ) =>
      track.keptIndexes.last == positions.length - 1 &&
      _distance(positions.last, track.positions.last) >
          outlierFloorLongSideFraction;

  /// 사다리 중 잡음 목표 안이고 약한 세기보다 점을 더 빼지 않는 가장 센 평활
  static SmoothedTrack _smoothWithinNoise(List<TrackPosition> positions) {
    SmoothedTrack? accepted;
    int? weakestKeptCount;
    for (final double strength in _ladderStrengths()) {
      final SmoothedTrack candidate = _smoothRobustly(positions, strength);
      final bool isWithinNoise =
          _residualRms(positions, candidate) <= noiseRmsLongSideFraction;
      weakestKeptCount ??= candidate.keptIndexes.length;
      final bool hasDroppedMorePoints =
          candidate.keptIndexes.length < weakestKeptCount;
      if (accepted != null && (!isWithinNoise || hasDroppedMorePoints)) break;
      accepted = candidate;
    }
    return accepted!;
  }

  /// 평활 세기 사다리 (약한 것부터)
  static Iterable<double> _ladderStrengths() sync* {
    for (
      int halfExponent = _ladderLowestHalfExponent;
      halfExponent <= _ladderHighestHalfExponent;
      halfExponent++
    ) {
      yield math.pow(10, halfExponent / 2).toDouble();
    }
  }

  /// 꺾임 방향 합: 왼쪽·오른쪽 중 작은 쪽이 상한 이상이면 S자
  static bool _isSCurve(List<TrackPosition> positions) {
    final List<double> headings = <double>[
      for (int index = 1; index < positions.length; index++)
        if (_distance(positions[index - 1], positions[index]) >
            _minimumSegmentLength)
          math.atan2(
            positions[index].y - positions[index - 1].y,
            positions[index].x - positions[index - 1].x,
          ),
    ];
    double positiveTurnDegrees = 0;
    double negativeTurnDegrees = 0;
    for (int index = 1; index < headings.length; index++) {
      double turn = headings[index] - headings[index - 1];
      // -π..π 로 감기
      turn = (turn + math.pi) % (2 * math.pi) - math.pi;
      final double turnDegrees = turn * 180 / math.pi;
      if (turnDegrees > 0) {
        positiveTurnDegrees += turnDegrees;
      } else {
        negativeTurnDegrees -= turnDegrees;
      }
    }
    return math.min(positiveTurnDegrees, negativeTurnDegrees) >=
        maximumOppositeTurnDegrees;
  }

  /// 세기 하나로 평활 > 잔차 큰 점 제외 > 다시 평활 (남긴 점이 그대로면 멈춤)
  static SmoothedTrack _smoothRobustly(
    List<TrackPosition> positions,
    double strength,
  ) {
    List<int> keptIndexes = List<int>.generate(
      positions.length,
      (int index) => index,
    );
    List<TrackPosition> smoothed = _smoothKept(
      positions,
      keptIndexes,
      strength,
    );
    for (int round = 0; round < outlierRounds; round++) {
      final List<int> nextKeptIndexes = _findInlierIndexes(
        positions,
        keptIndexes,
        smoothed,
      );
      if (_isSameIndexes(nextKeptIndexes, keptIndexes)) break;
      keptIndexes = nextKeptIndexes;
      smoothed = _smoothKept(positions, keptIndexes, strength);
    }
    return (positions: smoothed, keptIndexes: keptIndexes);
  }

  /// 남긴 점 잔차(평활 위치까지) 또는 뺀 점 잔차(평활 꺾은선까지) > 기준 이하 점 순번 (첫 점 유지)
  static List<int> _findInlierIndexes(
    List<TrackPosition> positions,
    List<int> keptIndexes,
    List<TrackPosition> smoothed,
  ) {
    final List<double> keptResiduals = <double>[
      for (int order = 0; order < keptIndexes.length; order++)
        _distance(positions[keptIndexes[order]], smoothed[order]),
    ];
    final double threshold = math.max(
      outlierFloorLongSideFraction,
      outlierMedianMultiplier * _median(keptResiduals),
    );
    final Map<int, double> residualByIndex = <int, double>{
      for (int order = 0; order < keptIndexes.length; order++)
        keptIndexes[order]: keptResiduals[order],
    };
    return <int>[
      for (int index = 0; index < positions.length; index++)
        if (index == 0 ||
            (residualByIndex[index] ??
                    _distanceToPolyline(positions[index], smoothed)) <=
                threshold)
          index,
    ];
  }

  /// 남긴 점 > 좌표별 Whittaker 평활 위치
  static List<TrackPosition> _smoothKept(
    List<TrackPosition> positions,
    List<int> keptIndexes,
    double strength,
  ) {
    final List<TrackPosition> kept = <TrackPosition>[
      for (final int index in keptIndexes) positions[index],
    ];
    final List<double> chordParameters = <double>[0];
    for (int order = 1; order < kept.length; order++) {
      chordParameters.add(
        chordParameters.last + _distance(kept[order - 1], kept[order]),
      );
    }
    final List<double> weights = <double>[
      for (int order = 0; order < kept.length; order++)
        order == 0 ? firstPointWeight : 1,
    ];
    final List<double> smoothedX = WhittakerSmoother.solve(
      chordParameters,
      <double>[for (final TrackPosition position in kept) position.x],
      weights,
      strength,
    );
    final List<double> smoothedY = WhittakerSmoother.solve(
      chordParameters,
      <double>[for (final TrackPosition position in kept) position.y],
      weights,
      strength,
    );
    return <TrackPosition>[
      for (int order = 0; order < kept.length; order++)
        (x: smoothedX[order], y: smoothedY[order]),
    ];
  }

  static double _residualRms(
    List<TrackPosition> positions,
    SmoothedTrack track,
  ) {
    double squaredSum = 0;
    for (int order = 0; order < track.keptIndexes.length; order++) {
      final double residual = _distance(
        positions[track.keptIndexes[order]],
        track.positions[order],
      );
      squaredSum += residual * residual;
    }
    return math.sqrt(squaredSum / track.keptIndexes.length);
  }

  static double _distance(TrackPosition first, TrackPosition second) {
    final double deltaX = first.x - second.x;
    final double deltaY = first.y - second.y;
    return math.sqrt(deltaX * deltaX + deltaY * deltaY);
  }

  /// 점 > 꺾은선 최단 거리
  static double _distanceToPolyline(
    TrackPosition point,
    List<TrackPosition> polyline,
  ) {
    if (polyline.length == 1) return _distance(point, polyline.first);
    double shortest = double.infinity;
    for (int index = 1; index < polyline.length; index++) {
      final TrackPosition start = polyline[index - 1];
      final TrackPosition end = polyline[index];
      final double segmentX = end.x - start.x;
      final double segmentY = end.y - start.y;
      final double squaredLength = segmentX * segmentX + segmentY * segmentY;
      final double ratio = squaredLength == 0
          ? 0
          : (((point.x - start.x) * segmentX + (point.y - start.y) * segmentY) /
                    squaredLength)
                .clamp(0.0, 1.0);
      shortest = math.min(
        shortest,
        _distance(point, (
          x: start.x + segmentX * ratio,
          y: start.y + segmentY * ratio,
        )),
      );
    }
    return shortest;
  }

  /// 중앙값 (짝수 개면 가운데 두 값 평균)
  static double _median(List<double> residuals) {
    final List<double> sorted = List<double>.of(residuals)..sort();
    final int middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }

  static bool _isSameIndexes(List<int> first, List<int> second) {
    if (first.length != second.length) return false;
    for (int index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }
}
