import 'dart:math' as math;
import 'dart:typed_data';

import 'camera_shift_estimator.dart';
import 'gray_frame.dart';
import 'gray_image_operations.dart';
import 'pixel_component.dart';
import 'projective_parabola.dart';

/// 하강 후보 점: 순번(30fps 간격), 영역 안 중심(px), 넓이(px)
typedef DescentDot = ({int sample, double x, double y, int area});

/// 하강 재등장 탐색 (#177): 상승이 끊긴 뒤 같은 장면에서 위에서 들어와 아래로 떨어지는 작은 밝은 점 사슬
/// 점: 앞뒤(±2 순번, 정수 이동 보정)보다 모두 밝은 작은 덩어리, 큰 움직임(사람·클럽) 근처 제외
/// 사슬: 연속 순번, 아래로 고른 속도, 가로 이동 작고 고름, 시작은 화면 위쪽 (놓침 1 허용)
/// px 값은 긴 변 1920 기준, 다른 크기는 비례
abstract final class FlightDescentSearcher {
  static const double referenceLongSidePixels = 1920;
  // 밝은 점: 앞뒤 차이 하한, 밝기 하한
  static const int minimumBrightnessGain = 18;
  static const int minimumBrightness = 120;
  // 큰 움직임: 차이 하한, 넓히는 반경(px), 넓힌 덩어리 넓이 하한(px, 기준 긴 변)
  // 넓이 하한은 사람·클럽 크기: 공이 깃발 옆을 지나며 붙은 덩어리(#177 실측 2358px)는 남김
  static const int largeMotionDifference = 25;
  static const int largeMotionDilateRadius = 2;
  static const int largeMotionMinimumArea = 6000;
  // 점 덩어리 크기 범위 (px, 기준 긴 변): 넓이, 폭, 높이(빠른 공은 세로 줄)
  static const int minimumDotArea = 3;
  static const int maximumDotArea = 200;
  static const int maximumDotWidth = 14;
  static const int maximumDotHeight = 50;
  // 사슬 이음: 순번당 아래 이동 범위, 가로 이동 상한 (px, 기준 긴 변), 속도 변화 허용 (비율 + px)
  static const double minimumStepDown = 15;
  static const double maximumStepDown = 120;
  static const double maximumStepSideways = 12;
  // 순번당 가로 이동 변화 상한 (px, 기준 긴 변): 좌우로 꺾이는 잡음 연결 제외
  static const double maximumSidewaysChange = 6;
  static const double stepSpeedChangeRatio = 0.4;
  static const double stepSpeedChangeSlackPixels = 6;
  // 사슬 시작 높이 상한 (화면 높이 비율): 위 가장자리로 나간 공은 위쪽에서 다시 들어옴
  static const double entryMaximumHeightRatio = 0.25;
  // 최소 사슬 길이, 허용 놓침 수
  static const int minimumChainLength = 4;
  static const int maximumMissCount = 1;

  /// 한 순번의 후보 점: 앞(-2)·현재·뒤(+2) 영역 밝기 > 영역 안 점 목록
  static List<DescentDot> findDots({
    required int sample,
    required GrayFrame previous,
    required GrayFrame current,
    required GrayFrame next,
    required double frameLongSidePixels,
  }) {
    final double scale = frameLongSidePixels / referenceLongSidePixels;
    final int width = current.width;
    final int height = current.height;
    // 앞뒤 프레임을 현재에 맞춤 (카메라 이동이 만든 가장자리 밝기 차이 제거)
    final Uint8List previousPixels = CameraShiftEstimator.align(
      frame: previous,
      referencePixels: current.pixels,
    ).frame.pixels;
    final Uint8List nextPixels = CameraShiftEstimator.align(
      frame: next,
      referencePixels: current.pixels,
    ).frame.pixels;
    final Uint8List bright = Uint8List(width * height);
    final Uint8List moving = Uint8List(width * height);
    // 화소별 밝은 점 표시, 큰 차이 표시
    for (int index = 0; index < bright.length; index++) {
      final int brightness = current.pixels[index];
      final int gainFromPrevious = brightness - previousPixels[index];
      final int gainFromNext = brightness - nextPixels[index];
      if (gainFromPrevious.abs() > largeMotionDifference) moving[index] = 1;
      if (brightness > minimumBrightness &&
          math.min(gainFromPrevious, gainFromNext) > minimumBrightnessGain) {
        bright[index] = 1;
      }
    }
    // 큰 움직임 덩어리 근처 제외
    final Uint8List dilated = GrayImageOperations.dilateMask(
      moving,
      width,
      height,
      largeMotionDilateRadius,
    );
    final int largeArea = (largeMotionMinimumArea * scale * scale).round();
    final PixelComponentMap movingMap = PixelComponentFinder.find(
      dilated,
      width,
      height,
    );
    for (int index = 0; index < bright.length; index++) {
      final int label = movingMap.labels[index];
      if (label >= 0 && movingMap.components[label].area > largeArea) {
        bright[index] = 0;
      }
    }
    // 크기 범위 안 덩어리 > 중심
    final int minimumArea = math.max(
      1,
      (minimumDotArea * scale * scale).round(),
    );
    return <DescentDot>[
      for (final PixelComponent component in PixelComponentFinder.find(
        bright,
        width,
        height,
      ).components)
        if (component.area >= minimumArea &&
            component.area <= maximumDotArea * scale * scale &&
            component.boxWidth <= maximumDotWidth * scale &&
            component.boxHeight <= maximumDotHeight * scale)
          (
            sample: sample,
            x: component.centerX,
            y: component.centerY,
            area: component.area,
          ),
    ];
  }

  /// 순번별 후보 점 > 가장 긴 하강 사슬 (최소 길이 미만이면 빈 목록). entryMaximumY: 사슬 시작 y 상한(px)
  static List<DescentDot> linkChain(
    Map<int, List<DescentDot>> dotsBySample, {
    required double frameLongSidePixels,
    required double entryMaximumY,
  }) {
    final double scale = frameLongSidePixels / referenceLongSidePixels;
    final List<int> samples = dotsBySample.keys.toList()..sort();
    List<DescentDot> best = const <DescentDot>[];
    for (final int firstSample in samples) {
      for (final DescentDot start in dotsBySample[firstSample]!) {
        if (start.y > entryMaximumY) continue;
        final List<DescentDot> chain = _extendChain(start, dotsBySample, scale);
        if (chain.length > best.length) best = chain;
      }
    }
    return best.length >= minimumChainLength ? best : const <DescentDot>[];
  }

  /// 시작 점에서 다음 순번으로 가장 잘 맞는 점을 이어 붙임 (놓침 허용 수까지)
  static List<DescentDot> _extendChain(
    DescentDot start,
    Map<int, List<DescentDot>> dotsBySample,
    double scale,
  ) {
    final List<DescentDot> chain = <DescentDot>[start];
    int sample = start.sample;
    int missCount = 0;
    while (true) {
      sample++;
      final List<DescentDot>? dots = dotsBySample[sample];
      if (dots == null) break;
      final DescentDot last = chain.last;
      final int gap = sample - last.sample;
      final DescentDot? beforeLast = chain.length > 1
          ? chain[chain.length - 2]
          : null;
      final double? previousStepDown = beforeLast == null
          ? null
          : (last.y - beforeLast.y) / (last.sample - beforeLast.sample);
      final double? previousStepSideways = beforeLast == null
          ? null
          : (last.x - beforeLast.x) / (last.sample - beforeLast.sample);
      DescentDot? chosen;
      double chosenCost = double.infinity;
      for (final DescentDot dot in dots) {
        final double stepDown = (dot.y - last.y) / gap;
        final double stepSideways = (dot.x - last.x) / gap;
        if (stepDown < minimumStepDown * scale ||
            stepDown > maximumStepDown * scale ||
            stepSideways.abs() > maximumStepSideways * scale) {
          continue;
        }
        if (previousStepDown != null &&
            ((stepDown - previousStepDown).abs() >
                    stepSpeedChangeRatio * previousStepDown +
                        stepSpeedChangeSlackPixels * scale ||
                (stepSideways - previousStepSideways!).abs() >
                    maximumSidewaysChange * scale)) {
          continue;
        }
        final double cost =
            stepSideways.abs() +
            (stepDown - (previousStepDown ?? stepDown)).abs();
        if (cost < chosenCost) {
          chosenCost = cost;
          chosen = dot;
        }
      }
      if (chosen != null) {
        chain.add(chosen);
        missCount = 0;
      } else if (++missCount > maximumMissCount) {
        break;
      }
    }
    return chain;
  }

  /// 사슬 점 > 시각·화면 px 점 (영역 왼쪽 위 더함)
  static List<TimedPixelPoint> toFramePoints(
    List<DescentDot> chain, {
    required double Function(int sample) toSeconds,
    required int regionLeft,
    required int regionTop,
  }) => <TimedPixelPoint>[
    for (final DescentDot dot in chain)
      (
        timeSeconds: toSeconds(dot.sample),
        x: dot.x + regionLeft,
        y: dot.y + regionTop,
      ),
  ];
}
