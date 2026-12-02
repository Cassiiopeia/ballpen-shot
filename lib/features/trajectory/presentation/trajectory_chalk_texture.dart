import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// 분필 질감: 고정 시드 난수로 굵기 변동과 가루 빠진 자리(구멍) 좌표 제공
/// 같은 표본과 굵기면 구멍 좌표 재사용 > 프레임마다 떨리지 않음
class TrajectoryChalkTexture {
  // 난수 시드와 굵기 변동 표 길이
  static const int _noiseSeed = 20261202;
  static const int _widthNoiseLength = 256;

  // 굵기 변동 범위 (기준 굵기 대비 배율)
  static const double _minimumWidthFactor = 0.82;
  static const double _maximumWidthFactor = 1.06;

  // 표본 구간 하나에 찍는 구멍 수
  static const int _holesPerSample = 5;

  // 구멍 좌표 1개가 차지하는 실수 개수 (x, y)
  static const int _coordinatesPerHole = 2;

  // 구멍이 퍼지는 폭과 구멍 지름 (선 굵기 대비 배율), 최소 지름(논리 픽셀)
  static const double _holeSpreadRatio = 1.0;
  static const double _holeDiameterRatio = 0.1;
  static const double _minimumHoleDiameterPixels = 0.7;

  static final List<double> _widthNoise = _buildWidthNoise();

  List<Offset>? _cachedScreenSamples;
  double _cachedStrokeWidthPixels = -1;
  Float32List _holeCoordinates = Float32List(0);

  /// 표본 인덱스 > 굵기 배율 (표본마다 고정)
  static double widthFactorAt(int sampleIndex) {
    final noise = _widthNoise[sampleIndex % _widthNoiseLength];
    return _minimumWidthFactor +
        (_maximumWidthFactor - _minimumWidthFactor) * noise;
  }

  /// 선 굵기 > 구멍 지름
  static double holeDiameterFor(double strokeWidthPixels) => math.max(
    _minimumHoleDiameterPixels,
    strokeWidthPixels * _holeDiameterRatio,
  );

  /// 보이는 표본 구간의 구멍 좌표 (x, y 반복, 캐시 버퍼의 뷰)
  Float32List resolveHoleCoordinates({
    required List<Offset> screenSamples,
    required double strokeWidthPixels,
    required double startSampleIndex,
    required double endSampleIndex,
  }) {
    if (!identical(screenSamples, _cachedScreenSamples) ||
        strokeWidthPixels != _cachedStrokeWidthPixels) {
      _cachedScreenSamples = screenSamples;
      _cachedStrokeWidthPixels = strokeWidthPixels;
      _holeCoordinates = _buildHoleCoordinates(
        screenSamples,
        strokeWidthPixels,
      );
    }
    const coordinatesPerSample = _holesPerSample * _coordinatesPerHole;
    final startOffset = (startSampleIndex.floor() * coordinatesPerSample).clamp(
      0,
      _holeCoordinates.length,
    );
    final endOffset = (endSampleIndex.ceil() * coordinatesPerSample).clamp(
      startOffset,
      _holeCoordinates.length,
    );
    return Float32List.sublistView(_holeCoordinates, startOffset, endOffset);
  }

  static List<double> _buildWidthNoise() {
    final random = math.Random(_noiseSeed);
    return List<double>.generate(
      _widthNoiseLength,
      (_) => random.nextDouble(),
      growable: false,
    );
  }

  /// 표본 구간마다 선 폭 안쪽 임의 위치에 구멍 배치 (표본 순서대로 고정 난수 소비)
  static Float32List _buildHoleCoordinates(
    List<Offset> screenSamples,
    double strokeWidthPixels,
  ) {
    final random = math.Random(_noiseSeed);
    final spanCount = math.max(0, screenSamples.length - 1);
    final coordinates = Float32List(
      spanCount * _holesPerSample * _coordinatesPerHole,
    );
    var coordinateIndex = 0;
    for (var sampleIndex = 0; sampleIndex < spanCount; sampleIndex++) {
      final spanStart = screenSamples[sampleIndex];
      final spanVector = screenSamples[sampleIndex + 1] - spanStart;
      final spanLength = spanVector.distance;
      final normal = spanLength > 0
          ? Offset(-spanVector.dy, spanVector.dx) / spanLength
          : Offset.zero;
      for (var holeIndex = 0; holeIndex < _holesPerSample; holeIndex++) {
        final alongFraction = random.nextDouble();
        final acrossDistance =
            (random.nextDouble() - 0.5) * strokeWidthPixels * _holeSpreadRatio;
        final hole =
            spanStart + spanVector * alongFraction + normal * acrossDistance;
        coordinates[coordinateIndex++] = hole.dx;
        coordinates[coordinateIndex++] = hole.dy;
      }
    }
    return coordinates;
  }
}
