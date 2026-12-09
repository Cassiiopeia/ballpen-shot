import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_depth.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_ground_fade.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 보이는 궤적 구간: 화면 좌표 표본 캐시, 진행 구간 > 점 목록과 Path
/// 정규화 표본 목록(같은 객체)과 size가 같으면 화면 좌표 표본 재사용, 점 목록과 Path는 버퍼 재사용
class TrajectoryVisiblePath {
  List<Offset>? _cachedSamples;
  Size? _cachedSize;
  List<double>? _cachedCameraDistances;

  List<Offset> _screenSamples = const <Offset>[];

  // 표본별 출발점부터의 경로 길이 (논리 픽셀, screenSamples와 같은 순서)
  List<double> _cumulativeLengthsPixels = const <double>[];

  // 표본별 원근 굵기 배율 (출발 1, 멀어질수록 작음, TrajectoryDepth)
  List<double> _depthWidthFactors = const <double>[];

  // 지면 페이드 불투명 도달 길이 (논리 픽셀): 출발점에서 이 길이까지 투명 > 불투명
  // 머리가 아직 이 길이에 못 닿았으면 머리까지 길이로 줄여, 타구 직후부터 머리 쪽이 보임
  double groundFadeEndLengthPixels = 0;

  // 경로 전체 기준 지면 페이드 길이 (머리가 충분히 나간 뒤의 값)
  double _fullGroundFadeEndLengthPixels = 0;

  // 높이 기준 2색 전환 지점 (소수 표본 인덱스): 상승 구간에서 정점 높이 75%에 처음 도달하는 위치
  double peakColorSplitSampleIndex = 0;

  // 화면 좌표 표본이나 지면 페이드 길이가 바뀔 때마다 1 증가 (지면 페이드 마스크 캐시 무효화용)
  int geometryRevision = 0;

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

  List<double> get cumulativeLengthsPixels => _cumulativeLengthsPixels;

  // 경로 출발점 (화면 좌표)
  Offset get launchPoint => _screenSamples.first;

  /// 보이는 구간의 꼬리 끝이 지면 페이드 구간 안에 있는지 여부
  bool get isGroundFadeZoneVisible =>
      lengthPixelsAt(sampleIndexes.first) < groundFadeEndLengthPixels;

  /// 소수 표본 인덱스 > 출발점부터의 경로 길이 (논리 픽셀)
  double lengthPixelsAt(double sampleIndex) {
    final sampleIndexLimit = _cumulativeLengthsPixels.length - 1;
    if (sampleIndexLimit <= 0) {
      return 0;
    }
    final clampedSampleIndex = sampleIndex.clamp(0.0, sampleIndexLimit);
    final lowerSampleIndex = clampedSampleIndex.floor();
    final upperSampleIndex = math.min(lowerSampleIndex + 1, sampleIndexLimit);
    final lowerLength = _cumulativeLengthsPixels[lowerSampleIndex];
    return lowerLength +
        (_cumulativeLengthsPixels[upperSampleIndex] - lowerLength) *
            (clampedSampleIndex - lowerSampleIndex);
  }

  /// 출발점부터의 경로 길이 > 경로 위 점 (화면 좌표, 범위 밖은 양 끝)
  Offset pointAtLength(double lengthPixels) {
    final lengths = _cumulativeLengthsPixels;
    var upperSampleIndex = 1;
    while (upperSampleIndex < lengths.length - 1 &&
        lengths[upperSampleIndex] < lengthPixels) {
      upperSampleIndex++;
    }
    if (upperSampleIndex >= lengths.length) {
      return _screenSamples.first;
    }
    final lowerLength = lengths[upperSampleIndex - 1];
    final spanLength = lengths[upperSampleIndex] - lowerLength;
    final spanRatio = spanLength == 0
        ? 0.0
        : ((lengthPixels - lowerLength) / spanLength).clamp(0.0, 1.0);
    return Offset.lerp(
      _screenSamples[upperSampleIndex - 1],
      _screenSamples[upperSampleIndex],
      spanRatio,
    )!;
  }

  /// 소수 표본 인덱스 > 원근 굵기 배율 (표본 사이 선형 보간)
  double depthWidthFactorAt(double sampleIndex) {
    final sampleIndexLimit = _depthWidthFactors.length - 1;
    if (sampleIndexLimit < 0) {
      return 1;
    }
    final clampedSampleIndex = sampleIndex.clamp(0.0, sampleIndexLimit);
    final lowerSampleIndex = clampedSampleIndex.floor();
    final upperSampleIndex = math.min(lowerSampleIndex + 1, sampleIndexLimit);
    final lowerFactor = _depthWidthFactors[lowerSampleIndex];
    return lowerFactor +
        (_depthWidthFactors[upperSampleIndex] - lowerFactor) *
            (clampedSampleIndex - lowerSampleIndex);
  }

  /// 소수 표본 인덱스 > 경로 위 점 (화면 좌표)
  Offset pointAtSampleIndex(double sampleIndex) {
    final limit = _screenSamples.length - 1;
    final lower = sampleIndex.floor().clamp(0, limit);
    final upper = math.min(lower + 1, limit);
    return Offset.lerp(
      _screenSamples[lower],
      _screenSamples[upper],
      sampleIndex - lower,
    )!;
  }

  /// 표본 인덱스 > 경로 전체 기준 진행률(0..1)
  double pathProgressAt(double sampleIndex) => sampleIndex / lastSampleIndex;

  /// 진행 구간 갱신: 화면 좌표 표본 확인 > 점 목록 > 지면 페이드 길이 > Path와 경계
  /// samples: 그릴 프레임의 정규화 표본 (진행률 균등 간격), isGroundPath: 땅볼 선
  /// cameraDistances: 표본별 카메라 거리 (물리 궤적 3D 투영, 단위 무관), null이면 화면 길이로 원근 추정
  void update({
    required List<Offset> samples,
    required bool isGroundPath,
    required Size size,
    required double startProgress,
    required double endProgress,
    List<double>? cameraDistances,
  }) {
    _resolveScreenSamples(samples, isGroundPath, size, cameraDistances);
    _collectPoints(startProgress, endProgress);
    _fitGroundFadeToHead();
    _rebuildPathAndBounds();
  }

  /// 지면 페이드 길이 > min(경로 전체 기준, 출발점에서 머리까지 길이) (머리 길이 0이면 전체 기준 그대로)
  void _fitGroundFadeToHead() {
    final headLengthPixels = lengthPixelsAt(sampleIndexes.last);
    final fittedFadeEndLengthPixels = headLengthPixels > 0
        ? math.min(_fullGroundFadeEndLengthPixels, headLengthPixels)
        : _fullGroundFadeEndLengthPixels;
    if (fittedFadeEndLengthPixels == groundFadeEndLengthPixels) {
      return;
    }
    groundFadeEndLengthPixels = fittedFadeEndLengthPixels;
    geometryRevision++;
  }

  /// 정규화 표본 > 화면 좌표 표본, 누적 길이, 원근 배율, 전체 기준 지면 페이드 길이 (표본 목록, size, 거리 변경 시에만)
  void _resolveScreenSamples(
    List<Offset> samples,
    bool isGroundPath,
    Size size,
    List<double>? cameraDistances,
  ) {
    if (identical(samples, _cachedSamples) &&
        size == _cachedSize &&
        identical(cameraDistances, _cachedCameraDistances)) {
      return;
    }
    _cachedSamples = samples;
    _cachedSize = size;
    _cachedCameraDistances = cameraDistances;
    geometryRevision++;
    _screenSamples = <Offset>[
      for (final sample in samples)
        Offset(sample.dx * size.width, sample.dy * size.height),
    ];
    var pathLengthPixels = 0.0;
    _cumulativeLengthsPixels = <double>[
      for (var index = 0; index < _screenSamples.length; index++)
        pathLengthPixels += index == 0
            ? 0
            : (_screenSamples[index] - _screenSamples[index - 1]).distance,
    ];
    _depthWidthFactors = TrajectoryDepth.widthFactorsForSamples(
      cumulativeLengthsPixels: _cumulativeLengthsPixels,
      cameraDistances: cameraDistances,
    );
    _fullGroundFadeEndLengthPixels = TrajectoryGroundFade.fadeEndLengthPixels(
      pathLengthPixels: pathLengthPixels,
      canvasHeightPixels: size.height,
      isGroundPath: isGroundPath,
    );
    peakColorSplitSampleIndex = _findPeakColorSplitSampleIndex();
  }

  /// 출발점 높이 > 정점 높이 중 75%에 처음 도달하는 위치 (화면 y는 위로 갈수록 작음, 표본 사이 선형 보간)
  double _findPeakColorSplitSampleIndex() {
    final launchY = _screenSamples.first.dy;
    final apexY = _screenSamples.fold<double>(
      launchY,
      (highestY, sample) => math.min(highestY, sample.dy),
    );
    final splitY =
        launchY - (launchY - apexY) * TrajectoryStyle.peakColorStartHeightRatio;
    for (var index = 1; index < _screenSamples.length; index++) {
      final previousY = _screenSamples[index - 1].dy;
      final currentY = _screenSamples[index].dy;
      if (currentY > splitY) continue;
      final spanHeight = previousY - currentY;
      return index -
          1 +
          (spanHeight <= 0 ? 0.0 : ((previousY - splitY) / spanHeight));
    }
    return _screenSamples.length - 1;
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
