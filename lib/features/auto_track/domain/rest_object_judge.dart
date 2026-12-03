import 'dart:math' as math;

import 'gray_frame.dart';
import 'rest_ball.dart';

/// 정지 물체 판정: ball 공, uncertain 단서 하나만 어긋남, otherObject 신발·몸·클럽 등, background 하늘·구름·먼 배경
enum RestObjectKind { ball, uncertain, otherObject, background }

/// 정지 물체의 단서 값과 판정 (밝기는 회색 단계 0..255, 비율은 0..1)
class RestObjectJudgement {
  const RestObjectJudgement({
    required this.contrast,
    required this.brightRingShare,
    required this.sectorSpread,
    required this.darkRingShare,
    required this.backgroundBrightness,
    required this.backgroundTexture,
  });

  // 둘레보다 물체가 밝은 정도
  final double contrast;
  // 둘레 중 물체만큼 밝은 화소 비율 (더 큰 밝은 물체의 일부면 큼)
  final double brightRingShare;
  // 둘레 8방향 밝기 차 / 대비 (한쪽에 다른 물체가 붙으면 큼)
  final double sectorSpread;
  // 둘레 중 어두운 화소 비율 (옷·신발·그림자)
  final double darkRingShare;
  final double backgroundBrightness;
  // 둘레의 가로 이웃 밝기 차 중앙값 (하늘·구름은 매끈함)
  final double backgroundTexture;

  bool get isLowContrast => contrast < RestObjectJudge.minimumContrast;
  bool get isPartOfBrightArea =>
      brightRingShare > RestObjectJudge.maximumBrightRingShare;
  bool get isUnevenSurroundings =>
      sectorSpread > RestObjectJudge.maximumSectorSpread;
  bool get isDarkSurroundings =>
      darkRingShare > RestObjectJudge.maximumDarkRingShare;
  bool get isSkyLike =>
      backgroundBrightness >= RestObjectJudge.minimumSkyBrightness &&
      backgroundTexture <= RestObjectJudge.maximumSkyTexture;

  /// 어긋난 단서 수
  int get failedCueCount => <bool>[
    isLowContrast,
    isPartOfBrightArea,
    isUnevenSurroundings,
    isDarkSurroundings,
    isSkyLike,
  ].where((bool isFailed) => isFailed).length;

  /// 단서 하나만으로는 버리지 않음
  RestObjectKind get kind {
    if (failedCueCount == 0) return RestObjectKind.ball;
    if (failedCueCount < RestObjectJudge.rejectingCueCount) {
      return RestObjectKind.uncertain;
    }
    return isSkyLike ? RestObjectKind.background : RestObjectKind.otherObject;
  }

  bool get isRejectedAsBall =>
      kind == RestObjectKind.otherObject || kind == RestObjectKind.background;

  /// 옷 위의 밝은 무늬: 공이 아니고 둘레 대부분이 어두움
  bool get isMarkOnDarkClothing =>
      isRejectedAsBall &&
      darkRingShare > RestObjectJudge.minimumClothingDarkRingShare;

  /// 진단 표시: 판정과 단서 값
  String describe() =>
      '${kind.name}'
      ' contrast=${contrast.round()}'
      ' brightRing=${brightRingShare.toStringAsFixed(2)}'
      ' spread=${sectorSpread.toStringAsFixed(2)}'
      ' darkRing=${darkRingShare.toStringAsFixed(2)}'
      ' back=${backgroundBrightness.round()}/${backgroundTexture.round()}';
}

/// 정지 물체가 홀로 놓인 공인지 판정: 제자리가 비었으면 가까운 공 위치 보정 > 중심 밝기 > 둘레 고리 표본 > 단서 값
/// 단서 5개: 대비, 둘레의 밝은 화소, 방향별 차이, 어두운 화소, 하늘 같은 배경
abstract final class RestObjectJudge {
  // 문턱 근거: 라벨 조각의 공은 대비 88 이상, 밝은 둘레 0.01 이하, 방향 차 0.39 이하, 어두운 둘레 0.09 이하 (#111)
  static const double minimumContrast = 70;
  static const double maximumBrightRingShare = 0.08;
  static const double maximumSectorSpread = 0.55;
  static const double maximumDarkRingShare = 0.12;
  static const double minimumSkyBrightness = 135;
  static const double maximumSkyTexture = 2.5;
  static const int rejectingCueCount = 2;
  // 옷 위 무늬로 보는 어두운 둘레 비율 하한
  // 실측: 몸 조각 0.80 이상, 타구음이 맞는 신발·공 위치 0.24 이하 (#62)
  static const double minimumClothingDarkRingShare = 0.5;
  // 어두운 화소 밝기 상한, 둘레에서 밝다고 보는 높이 (대비 대비 비율)
  static const int darkBrightness = 60;
  static const double brightLevelRatio = 0.6;
  // 중심 표본 반지름 (지름 대비)과 최소 픽셀, 중심 밝기 분위
  static const double coreRadiusRatio = 0.35;
  static const double minimumCoreRadiusPixels = 1.5;
  static const double coreBrightnessQuantile = 0.75;
  // 둘레 고리 안·밖 반지름: 지름 배수와 공 반지름 밖 최소 여유 (픽셀)
  static const double innerRingRatio = 1;
  static const double outerRingRatio = 2.2;
  static const double innerRingMarginPixels = 3;
  static const double outerRingMarginPixels = 9;
  static const int sectorCount = 8;
  // 제자리 대비가 낮을 때 공을 다시 찾는 반경 (픽셀)
  // 흔들림 보정 오차로 먼 공(지름 4px)이 4~5px 어긋남, 필드 실측 (#62)
  static const int maximumRecenterPixels = 5;

  /// frame: 공이 정지해 있던 프레임 (restBall과 같은 좌표계)
  /// 제자리 대비가 낮고 가까이에 단서가 모두 맞는 공이 있으면 그 위치의 판정
  static RestObjectJudgement judge(GrayFrame frame, RestBall restBall) {
    final RestObjectJudgement atRest = _judgeAt(frame, restBall);
    if (!atRest.isLowContrast) return atRest;
    final RestObjectJudgement nearby = _findHighestContrastNearby(
      frame,
      restBall,
    );
    return nearby.kind == RestObjectKind.ball ? nearby : atRest;
  }

  /// 반경 안 1픽셀 간격 위치 중 대비가 가장 큰 곳의 판정
  static RestObjectJudgement _findHighestContrastNearby(
    GrayFrame frame,
    RestBall restBall,
  ) =>
      <RestObjectJudgement>[
        for (
          int offsetY = -maximumRecenterPixels;
          offsetY <= maximumRecenterPixels;
          offsetY++
        )
          for (
            int offsetX = -maximumRecenterPixels;
            offsetX <= maximumRecenterPixels;
            offsetX++
          )
            _judgeAt(frame, restBall.movedBy(offsetX, offsetY)),
      ].reduce(
        (RestObjectJudgement best, RestObjectJudgement next) =>
            next.contrast > best.contrast ? next : best,
      );

  /// 주어진 위치의 단서 값
  static RestObjectJudgement _judgeAt(GrayFrame frame, RestBall restBall) {
    final _RingSample sample = _sample(frame, restBall);
    final double background = _quantile(sample.ring, 0.5);
    final double contrast = math.max(
      _quantile(sample.core, coreBrightnessQuantile) - background,
      1,
    );
    final List<double> sectorMedians = <double>[
      for (final List<int> sector in sample.sectors)
        if (sector.isNotEmpty) _quantile(sector, 0.5),
    ]..sort();
    // 가장 밝은·어두운 방향 하나씩 제외 (티·그림자 한 방향 허용)
    final double spread = sectorMedians.length < 4
        ? 0
        : (sectorMedians[sectorMedians.length - 2] - sectorMedians[1]) /
              contrast;
    return RestObjectJudgement(
      contrast: contrast,
      brightRingShare: _share(
        sample.ring,
        (int brightness) =>
            brightness > background + brightLevelRatio * contrast,
      ),
      sectorSpread: spread,
      darkRingShare: _share(
        sample.ring,
        (int brightness) => brightness < darkBrightness,
      ),
      backgroundBrightness: background,
      backgroundTexture: _quantile(sample.steps, 0.5),
    );
  }

  /// 공 위치 주변 화소 > 중심, 둘레 고리, 방향별 고리, 고리의 가로 이웃 차
  static _RingSample _sample(GrayFrame frame, RestBall restBall) {
    final double radius = restBall.diameter / 2;
    final double coreRadius = math.max(
      coreRadiusRatio * restBall.diameter,
      minimumCoreRadiusPixels,
    );
    final double inner = math.max(
      innerRingRatio * restBall.diameter,
      radius + innerRingMarginPixels,
    );
    final double outer = math.max(
      outerRingRatio * restBall.diameter,
      radius + outerRingMarginPixels,
    );
    final _RingSample sample = _RingSample();
    final int top = math.max(0, (restBall.centerY - outer).floor());
    final int bottom = math.min(
      frame.height - 1,
      (restBall.centerY + outer).ceil(),
    );
    final int left = math.max(0, (restBall.centerX - outer).floor());
    final int right = math.min(
      frame.width - 1,
      (restBall.centerX + outer).ceil(),
    );
    for (int row = top; row <= bottom; row++) {
      for (int column = left; column <= right; column++) {
        final double offsetX = column - restBall.centerX;
        final double offsetY = row - restBall.centerY;
        final double distance = math.sqrt(
          offsetX * offsetX + offsetY * offsetY,
        );
        final int pixelIndex = row * frame.width + column;
        final int brightness = frame.pixels[pixelIndex];
        if (distance <= coreRadius) sample.core.add(brightness);
        if (distance < inner || distance > outer) continue;
        sample.ring.add(brightness);
        final double turn = (math.atan2(offsetY, offsetX) + math.pi) / math.pi;
        sample.sectors[(turn * sectorCount / 2).floor() % sectorCount].add(
          brightness,
        );
        if (column < frame.width - 1) {
          sample.steps.add((frame.pixels[pixelIndex + 1] - brightness).abs());
        }
      }
    }
    return sample;
  }

  static double _quantile(List<int> samples, double quantile) {
    if (samples.isEmpty) return 0;
    final List<int> sorted = List<int>.of(samples)..sort();
    return sorted[((sorted.length - 1) * quantile).round()].toDouble();
  }

  static double _share(
    List<int> samples,
    bool Function(int brightness) isCounted,
  ) => samples.isEmpty ? 0 : samples.where(isCounted).length / samples.length;
}

/// 정지 물체 주변 화소 표본
class _RingSample {
  final List<int> core = <int>[];
  final List<int> ring = <int>[];
  final List<int> steps = <int>[];
  final List<List<int>> sectors = <List<int>>[
    for (int index = 0; index < RestObjectJudge.sectorCount; index++) <int>[],
  ];
}
