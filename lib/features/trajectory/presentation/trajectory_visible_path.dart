import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';

/// 보이는 궤적 구간: 화면 좌표 표본 캐시, 진행 구간 > 점 목록과 Path
/// curve와 size가 같으면 화면 좌표 표본 재사용, 점 목록과 Path는 버퍼 재사용
class TrajectoryVisiblePath {
  TrajectoryCurve? _cachedCurve;
  Size? _cachedSize;
  // 출발 페이드 반지름: 경로 전체 길이 대비 배율, 최소(선 굵기 대비 배율)
  static const double _launchFadeRadiusRatio = 0.07;
  static const double _minimumLaunchFadeWidthRatio = 3.5;

  List<Offset> _screenSamples = const <Offset>[];
  double _pathLengthPixels = 0;

  // 출발 페이드 반지름 (논리 픽셀): 출발점에서 이 거리까지 투명 > 불투명
  double launchFadeRadiusPixels = 0;

  // 보이는 구간의 화면 좌표 점 (양 끝은 보간 위치, 항상 2개 이상)
  final List<Offset> points = <Offset>[];

  // points와 같은 순서의 표본 인덱스 (소수 포함)
  final List<double> sampleIndexes = <double>[];

  final Path path = Path();

  Rect bounds = Rect.zero;

  List<Offset> get screenSamples => _screenSamples;

  // 진행률 계산용 분모 (표본 1개일 때 0 나눗셈 방지)
  double get lastSampleIndex =>
      math.max(1, _screenSamples.length - 1).toDouble();

  Offset get head => points.last;

  // 경로 출발점 (화면 좌표)
  Offset get launchPoint => _screenSamples.first;

  /// 보이는 구간이 출발 페이드 범위(반지름 * radiusFactor)에 걸쳐 있는지 여부
  bool isLaunchZoneVisible({double radiusFactor = 1}) =>
      (points.first - launchPoint).distance <
      launchFadeRadiusPixels * radiusFactor;

  /// 표본 인덱스 > 경로 전체 기준 진행률(0..1)
  double pathProgressAt(double sampleIndex) => sampleIndex / lastSampleIndex;

  /// 진행 구간 갱신: 화면 좌표 표본 확인 > 출발 페이드 반지름 > 점 목록 > Path와 경계
  void update({
    required TrajectoryCurve curve,
    required Size size,
    required double startProgress,
    required double endProgress,
    double strokeWidthPixels = 0,
  }) {
    _resolveScreenSamples(curve, size);
    launchFadeRadiusPixels = _pathLengthPixels == 0
        ? 0
        : math.max(
            _pathLengthPixels * _launchFadeRadiusRatio,
            strokeWidthPixels * _minimumLaunchFadeWidthRatio,
          );
    _collectPoints(startProgress, endProgress);
    _rebuildPathAndBounds();
  }

  /// 정규화 표본 > 화면 좌표 표본 (curve, size 변경 시에만 다시 계산)
  void _resolveScreenSamples(TrajectoryCurve curve, Size size) {
    if (identical(curve, _cachedCurve) && size == _cachedSize) {
      return;
    }
    _cachedCurve = curve;
    _cachedSize = size;
    _screenSamples = <Offset>[
      for (final sample in curve.samples)
        Offset(sample.dx * size.width, sample.dy * size.height),
    ];
    _pathLengthPixels = 0;
    for (var index = 1; index < _screenSamples.length; index++) {
      _pathLengthPixels +=
          (_screenSamples[index] - _screenSamples[index - 1]).distance;
    }
  }

  /// 진행 구간 > 양 끝 보간 점과 그 사이 표본
  void _collectPoints(double startProgress, double endProgress) {
    points.clear();
    sampleIndexes.clear();
    final sampleIndexLimit = _screenSamples.length - 1;
    final startSampleIndex = startProgress.clamp(0.0, 1.0) * sampleIndexLimit;
    final endSampleIndex = math.max(
      startSampleIndex,
      endProgress.clamp(0.0, 1.0) * sampleIndexLimit,
    );

    _addPoint(startSampleIndex);
    for (
      var sampleIndex = startSampleIndex.floor() + 1;
      sampleIndex < endSampleIndex;
      sampleIndex++
    ) {
      points.add(_screenSamples[sampleIndex]);
      sampleIndexes.add(sampleIndex.toDouble());
    }
    // 길이 0 구간도 점으로 찍히도록 끝점은 항상 추가
    _addPoint(endSampleIndex);
  }

  /// 소수 표본 인덱스의 보간 위치를 점 목록에 추가
  void _addPoint(double sampleIndex) {
    final sampleIndexLimit = _screenSamples.length - 1;
    final lowerSampleIndex = sampleIndex.floor().clamp(0, sampleIndexLimit);
    final upperSampleIndex = math.min(lowerSampleIndex + 1, sampleIndexLimit);
    points.add(
      Offset.lerp(
        _screenSamples[lowerSampleIndex],
        _screenSamples[upperSampleIndex],
        sampleIndex - lowerSampleIndex,
      )!,
    );
    sampleIndexes.add(sampleIndex);
  }

  void _rebuildPathAndBounds() {
    final firstPoint = points.first;
    var left = firstPoint.dx;
    var right = firstPoint.dx;
    var top = firstPoint.dy;
    var bottom = firstPoint.dy;
    path
      ..reset()
      ..moveTo(firstPoint.dx, firstPoint.dy);
    for (var pointIndex = 1; pointIndex < points.length; pointIndex++) {
      final point = points[pointIndex];
      path.lineTo(point.dx, point.dy);
      left = math.min(left, point.dx);
      right = math.max(right, point.dx);
      top = math.min(top, point.dy);
      bottom = math.max(bottom, point.dy);
    }
    bounds = Rect.fromLTRB(left, top, right, bottom);
  }
}
