import 'dart:math' as math;
import 'dart:typed_data';

import 'camera_motion_estimator.dart';
import 'camera_motion_settings.dart';
import 'frame_warper.dart';
import 'gray_frame.dart';
import 'plane_shift_estimator.dart';
import 'plane_transform.dart';

/// 한 층의 확인 결과: 잰 타일 수, 그중 남은 어긋남이 기준 안인 타일 수
typedef LayerCheck = ({int checkedTiles, int alignedTiles});

/// 카메라 포즈 확인 (#135): 추정에 쓰지 않은 타일(반 칸 어긋난 격자)로 남은 어긋남을 다시 잼
/// 층마다 질감 상위 타일 > 포즈로 되돌린 프레임과 평행 이동 비교 > 기준 안 타일 비율
class CameraPoseChecker {
  CameraPoseChecker(this.reference) {
    final int split = (reference.height * CameraMotionSettings.layerSplitRatio)
        .floor();
    _farTiles = _texturedTiles(0, split);
    _groundTiles = _texturedTiles(split, reference.height);
  }

  // 층마다 확인 타일 수
  static const int checkTileCount = 12;
  // 맞았다고 보는 남은 어긋남 상한 (px)
  static const double alignedShiftPixels = 2;
  // 믿을 수 있는 층: 잰 타일 하한, 맞은 타일 수·비율 하한 (실측: 실패 프레임 0~2/12, 정상 4/12 이상)
  static const int minimumCheckedTiles = 4;
  static const int minimumAlignedTiles = 3;
  static const double minimumAlignedRatio = 0.3;

  final GrayFrame reference;
  late final List<({int left, int top, ShiftPyramid pyramid})> _farTiles;
  late final List<({int left, int top, ShiftPyramid pyramid})> _groundTiles;

  /// 포즈 하나 확인: 먼 배경·지면 각각
  ({LayerCheck far, LayerCheck ground}) check(
    GrayFrame frame,
    CameraPose pose,
  ) => (
    far: _checkLayer(frame, pose.far, _farTiles),
    ground: _checkLayer(frame, pose.ground, _groundTiles),
  );

  /// 층 판정: 잰 타일이 충분하고 맞은 타일 수·비율이 하한 이상
  static bool isLayerReliable(LayerCheck check) =>
      check.checkedTiles >= minimumCheckedTiles &&
      check.alignedTiles >= minimumAlignedTiles &&
      check.alignedTiles >= check.checkedTiles * minimumAlignedRatio;

  LayerCheck _checkLayer(
    GrayFrame frame,
    PlaneTransform transform,
    List<({int left, int top, ShiftPyramid pyramid})> tiles,
  ) {
    const int side = CameraMotionSettings.tileSide;
    int checkedTiles = 0, alignedTiles = 0;
    for (final ({int left, int top, ShiftPyramid pyramid}) tile in tiles) {
      final WarpedFrame warped = FrameWarper.warp(
        frame,
        transform,
        left: tile.left,
        top: tile.top,
        width: side,
        height: side,
      );
      // 화면 밖으로 밀려난 타일은 판정에서 제외
      if (warped.outsideRatio > CameraMotionSettings.maximumOutsideRatio) {
        continue;
      }
      final PlaneShift shift = PlaneShiftEstimator.estimate(
        tile.pyramid,
        ShiftPyramid.build(warped.frame, warped.outside),
      );
      checkedTiles++;
      if (math.sqrt(shift.x * shift.x + shift.y * shift.y) <=
          alignedShiftPixels) {
        alignedTiles++;
      }
    }
    return (checkedTiles: checkedTiles, alignedTiles: alignedTiles);
  }

  /// 층 안 반 칸 어긋난 격자에서 가로·세로 기울기가 모두 있는 타일 상위
  List<({int left, int top, ShiftPyramid pyramid})> _texturedTiles(
    int topLimit,
    int bottomLimit,
  ) {
    const int side = CameraMotionSettings.tileSide;
    const int offset = side ~/ 2;
    final List<({int left, int top, int strength})> scored =
        <({int left, int top, int strength})>[];
    for (int top = topLimit + offset; top + side <= bottomLimit; top += side) {
      for (int left = offset; left + side <= reference.width; left += side) {
        scored.add((left: left, top: top, strength: _strength(left, top)));
      }
    }
    scored.sort(
      (
        ({int left, int top, int strength}) a,
        ({int left, int top, int strength}) b,
      ) => b.strength.compareTo(a.strength),
    );
    return <({int left, int top, ShiftPyramid pyramid})>[
      for (final ({int left, int top, int strength}) tile in scored.take(
        checkTileCount,
      ))
        (
          left: tile.left,
          top: tile.top,
          pyramid: ShiftPyramid.build(_crop(tile.left, tile.top), null),
        ),
    ];
  }

  /// 가로·세로 기울기 합 중 작은 쪽 (한 방향 무늬만 있으면 약함)
  int _strength(int left, int top) {
    const int side = CameraMotionSettings.tileSide;
    final int width = reference.width;
    final Uint8List pixels = reference.pixels;
    int horizontal = 0, vertical = 0;
    for (int row = top + 1; row < top + side - 1; row += 2) {
      for (int column = left + 1; column < left + side - 1; column += 2) {
        final int index = row * width + column;
        horizontal += (pixels[index + 1] - pixels[index - 1]).abs();
        vertical += (pixels[index + width] - pixels[index - width]).abs();
      }
    }
    return math.min(horizontal, vertical);
  }

  GrayFrame _crop(int left, int top) {
    const int side = CameraMotionSettings.tileSide;
    final Uint8List pixels = Uint8List(side * side);
    for (int row = 0; row < side; row++) {
      pixels.setRange(
        row * side,
        (row + 1) * side,
        reference.pixels,
        (top + row) * reference.width + left,
      );
    }
    return GrayFrame(
      width: side,
      height: side,
      pixels: pixels,
      timeSeconds: reference.timeSeconds,
    );
  }
}
