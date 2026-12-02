import 'dart:math' as math;
import 'dart:typed_data';

import 'analysis_settings.dart';
import 'gray_frame.dart';
import 'gray_image_operations.dart';
import 'pixel_component.dart';
import 'rest_ball.dart';

/// 정지 공 찾기: 창 평균의 top-hat > 정지 마스크 > 가는 선 제거 > 크기·모양 검사 > 창 사이 연결
/// 조건 4개: 주변보다 훨씬 밝음, 창 안에서 변하지 않음, 작고 둥긂, 최소 정지 시간 이상 유지
abstract final class RestBallFinder {
  // 배경 추정 사각 열림 반경 (픽셀): 한 변 19, 공 최대 지름의 약 2배
  static const int backgroundOpeningRadius = 9;
  // 창 안 밝기 변화 허용 폭 (회색 단계)
  static const int maximumStaticRange = 30;
  // 주변 대비 최소 밝기 차 (회색 단계)와 흰색까지 남은 밝기 대비 비율
  static const double minimumBrightnessGain = 35;
  static const double minimumWhiteGainRatio = 0.45;
  // 공 면적 범위 (픽셀)
  static const int minimumBallArea = 6;
  static const int maximumBallArea = 130;
  // 테두리 상자 가로/세로 비 범위와 상자 채움 비율 하한
  static const double minimumAspectRatio = 0.6;
  static const double maximumAspectRatio = 1.7;
  static const double minimumBoxFillRatio = 0.55;
  // 같은 공으로 보는 창 사이 위치 차 (픽셀)
  static const double sameBallDistance = 3;
  // 탐색을 시작하는 높이 (화면 높이 대비, 그 위는 건너뜀): 바닥의 공은 화면 아래쪽에 있음
  static const double searchTopRatio = 0.35;
  // 한 장짜리 면적을 셀 때 정지 덩어리 상자에 더하는 여유 (픽셀)
  static const int momentBoxMargin = 2;
  // 먼 공 경로: 3x3 열림이 지우는 작은 덩어리 중 공으로 볼 크기 (면적 픽셀, 상자 한 변 픽셀)
  // 짧은 변 360px 분석에서 7m 이상 먼 공은 지름 3~4px라 3x3 핵이 남지 않음 (#62)
  static const int minimumSmallBallArea = 4;
  static const int maximumSmallBallBoxSide = 4;

  /// 프레임 목록 > 정지 공 (창 단위 탐색 + 연결)
  static List<RestBall> find(
    List<GrayFrame> coarseFrames,
    AnalysisSettings settings,
  ) {
    const int windowFrames = AnalysisSettings.restWindowFrames;
    return link(<List<BallShape>>[
      for (
        int windowStart = 0;
        windowStart + windowFrames <= coarseFrames.length;
        windowStart += windowFrames
      )
        scanWindow(
          coarseFrames.sublist(windowStart, windowStart + windowFrames),
        ),
    ], settings);
  }

  /// 창별 공 모양 > 창 사이로 이어지는 정지 공 (최소 정지 창 수 이상만)
  static List<RestBall> link(
    List<List<BallShape>> shapesByWindow,
    AnalysisSettings settings,
  ) {
    const int windowFrames = AnalysisSettings.restWindowFrames;
    final List<_RestTrack> restTracks = <_RestTrack>[];
    for (final (int windowIndex, List<BallShape> shapes)
        in shapesByWindow.indexed) {
      final int windowStart = windowIndex * windowFrames;
      for (final BallShape shape in shapes) {
        final _RestTrack? matchedTrack = _findMatchingTrack(
          restTracks,
          shape,
          windowStart,
        );
        if (matchedTrack == null) {
          restTracks.add(
            _RestTrack(shape, windowStart, windowStart + windowFrames),
          );
        } else {
          matchedTrack.endCoarseIndex = windowStart + windowFrames;
          matchedTrack.diameters.add(shape.diameter);
        }
      }
    }
    final int minimumRestFrames =
        settings.minimumRestWindowCount * windowFrames;
    return <RestBall>[
      for (final _RestTrack track in restTracks)
        if (track.endCoarseIndex - track.firstCoarseIndex >= minimumRestFrames)
          RestBall(
            centerX: track.centerX,
            centerY: track.centerY,
            diameter: _median(track.diameters),
            firstCoarseIndex: track.firstCoarseIndex,
            endCoarseIndex: track.endCoarseIndex,
          ),
    ];
  }

  /// 창 하나에서 공 모양 덩어리 목록 (지름은 가운데 프레임 한 장에서 측정)
  /// 화면 위쪽(하늘·조명·먼 배경)은 건너뛰고 아래쪽 관심 영역만 탐색
  static List<BallShape> scanWindow(List<GrayFrame> window) {
    final int width = window.first.width;
    final int fullHeight = window.first.height;
    final int topRow = (fullHeight * searchTopRatio).floor();
    final int height = fullHeight - topRow;
    final List<Uint8List> windowPixels = <Uint8List>[
      for (final GrayFrame frame in window)
        Uint8List.sublistView(frame.pixels, topRow * width),
    ];
    final _WindowMasks masks = _buildMasks(windowPixels, width, height);
    final Uint8List openedMask = GrayImageOperations.openMaskThreeByThree(
      masks.restMask,
      width,
      height,
    );
    final PixelComponentMap restComponents = PixelComponentFinder.find(
      openedMask,
      width,
      height,
    );
    return <BallShape>[
      for (final PixelComponent component in restComponents.components)
        if (_isBallLike(component))
          _toBallShape(component, masks.momentMask, width, height, topRow),
      for (final PixelComponent component in _findSmallBallComponents(
        masks.restMask,
        openedMask,
        width,
        height,
      ))
        _toBallShape(component, masks.momentMask, width, height, topRow),
    ];
  }

  /// 먼 공: 열림 전 마스크의 작은 덩어리 중 열림에서 통째로 지워진 것 (상자 한 변 4px 이하, 둥긂)
  /// 가는 선은 가로세로 비·채움 검사에서 걸러짐
  static List<PixelComponent> _findSmallBallComponents(
    Uint8List restMask,
    Uint8List openedMask,
    int width,
    int height,
  ) => <PixelComponent>[
    for (final PixelComponent component in PixelComponentFinder.find(
      restMask,
      width,
      height,
    ).components)
      if (_isSmallBallLike(component) &&
          !component.pixelIndices.any(
            (int pixelIndex) => openedMask[pixelIndex] == 1,
          ))
        component,
  ];

  /// 창 프레임들 > 정지 마스크(창 평균 기준)와 가운데 프레임 마스크 (주변 배경보다 충분히 밝은 화소)
  static _WindowMasks _buildMasks(
    List<Uint8List> windowPixels,
    int width,
    int height,
  ) {
    final int pixelCount = width * height;
    final Uint8List meanImage = Uint8List(pixelCount);
    final Uint8List staticMask = Uint8List(pixelCount);
    // 화소별 평균과 변화 폭 (변화 폭이 허용 폭 안이면 정지)
    for (int pixelIndex = 0; pixelIndex < pixelCount; pixelIndex++) {
      int sum = 0, lowest = 255, highest = 0;
      for (final Uint8List pixels in windowPixels) {
        final int brightness = pixels[pixelIndex];
        sum += brightness;
        if (brightness < lowest) lowest = brightness;
        if (brightness > highest) highest = brightness;
      }
      meanImage[pixelIndex] = sum ~/ windowPixels.length;
      staticMask[pixelIndex] = highest - lowest < maximumStaticRange ? 1 : 0;
    }
    final Uint8List background = GrayImageOperations.openWithSquare(
      meanImage,
      width,
      height,
      backgroundOpeningRadius,
    );
    final Uint8List middlePixels = windowPixels[windowPixels.length ~/ 2];
    final Uint8List restMask = Uint8List(pixelCount);
    final Uint8List momentMask = Uint8List(pixelCount);
    // 주변 대비 밝기 차 검사 (정지 마스크는 평균 기준, 한 장 마스크는 가운데 프레임 기준)
    for (int pixelIndex = 0; pixelIndex < pixelCount; pixelIndex++) {
      final int localBackground = background[pixelIndex];
      final double requiredGain = math.max(
        minimumBrightnessGain,
        minimumWhiteGainRatio * (255 - localBackground),
      );
      if (staticMask[pixelIndex] == 1 &&
          meanImage[pixelIndex] - localBackground > requiredGain) {
        restMask[pixelIndex] = 1;
      }
      if (middlePixels[pixelIndex] - localBackground > requiredGain) {
        momentMask[pixelIndex] = 1;
      }
    }
    return _WindowMasks(restMask, momentMask);
  }

  /// 덩어리가 공 조건(크기, 가로세로 비, 상자 채움)을 만족하는지
  static bool _isBallLike(PixelComponent component) =>
      component.area >= minimumBallArea &&
      component.area <= maximumBallArea &&
      _isRound(component);

  /// 먼 공 크기(면적 4px 이상, 상자 한 변 4px 이하)이면서 둥근 덩어리인지
  static bool _isSmallBallLike(PixelComponent component) =>
      component.area >= minimumSmallBallArea &&
      component.boxWidth <= maximumSmallBallBoxSide &&
      component.boxHeight <= maximumSmallBallBoxSide &&
      _isRound(component);

  /// 가로세로 비와 상자 채움 비율이 공 범위인지
  static bool _isRound(PixelComponent component) {
    final double aspectRatio = component.boxWidth / component.boxHeight;
    final double boxFillRatio =
        component.area / (component.boxWidth * component.boxHeight);
    return aspectRatio >= minimumAspectRatio &&
        aspectRatio <= maximumAspectRatio &&
        boxFillRatio >= minimumBoxFillRatio;
  }

  /// 덩어리 > 공 모양 (정지 마스크는 흔들림만큼 공을 깎아내므로 지름은 가운데 프레임 한 장의 밝은 화소 수로 측정)
  static BallShape _toBallShape(
    PixelComponent component,
    Uint8List momentMask,
    int width,
    int height,
    int topRow,
  ) {
    int momentArea = 0;
    final int boxTop = math.max(component.top - momentBoxMargin, 0);
    final int boxBottom = math.min(
      component.bottom + momentBoxMargin,
      height - 1,
    );
    final int boxLeft = math.max(component.left - momentBoxMargin, 0);
    final int boxRight = math.min(component.right + momentBoxMargin, width - 1);
    for (int row = boxTop; row <= boxBottom; row++) {
      for (int column = boxLeft; column <= boxRight; column++) {
        momentArea += momentMask[row * width + column];
      }
    }
    // 한 장짜리 면적이 비정상적으로 크면(다른 물체와 붙음) 정지 면적 기준으로 제한
    final int measuredArea = math.min(
      math.max(momentArea, component.area),
      2 * component.area + 8,
    );
    return BallShape(
      component.centerX,
      component.centerY + topRow,
      2 * math.sqrt(measuredArea / math.pi),
    );
  }

  /// 직전 창까지 이어진 같은 위치의 정지 후보
  static _RestTrack? _findMatchingTrack(
    List<_RestTrack> restTracks,
    BallShape shape,
    int windowStart,
  ) {
    for (final _RestTrack track in restTracks) {
      final double distance = math.sqrt(
        math.pow(track.centerX - shape.centerX, 2) +
            math.pow(track.centerY - shape.centerY, 2),
      );
      if (distance < sameBallDistance && track.endCoarseIndex >= windowStart) {
        return track;
      }
    }
    return null;
  }

  static double _median(List<double> diameterSamples) {
    final List<double> sorted = List<double>.of(diameterSamples)..sort();
    final int middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }
}

/// 창 하나에서 찾은 공 모양: 위치와 지름 (분석 해상도 픽셀)
class BallShape {
  const BallShape(this.centerX, this.centerY, this.diameter);

  final double centerX;
  final double centerY;
  final double diameter;
}

/// 창 하나의 마스크 2장: 정지 마스크(창 평균 기준)와 한 장 마스크(가운데 프레임 기준)
class _WindowMasks {
  const _WindowMasks(this.restMask, this.momentMask);

  final Uint8List restMask;
  final Uint8List momentMask;
}

/// 창 사이로 이어지는 정지 후보 (위치는 처음 찾은 값 유지)
class _RestTrack {
  _RestTrack(BallShape shape, this.firstCoarseIndex, this.endCoarseIndex)
    : centerX = shape.centerX,
      centerY = shape.centerY,
      diameters = <double>[shape.diameter];

  final double centerX;
  final double centerY;
  final int firstCoarseIndex;
  int endCoarseIndex;
  final List<double> diameters;
}
