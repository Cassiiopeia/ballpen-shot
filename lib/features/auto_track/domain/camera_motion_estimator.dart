import 'dart:math' as math;
import 'dart:typed_data';

import 'align_kernel_bounds.dart';
import 'align_kernels.dart';
import 'gray_frame.dart';
import 'plane_shift_estimator.dart';
import 'camera_motion_settings.dart';
import 'frame_warper.dart';
import 'layer_transform_fitter.dart';
import 'plane_transform.dart';

/// 한 프레임의 카메라 움직임: 기준 좌표 > 그 프레임 좌표 (먼 배경, 지면)
typedef CameraPose = ({PlaneTransform far, PlaneTransform ground});

typedef _Tile = ({int left, int top, ShiftPyramid pyramid});

/// 카메라 움직임 추정 (#132): 프레임마다 기준 프레임에 직접 맞춤 (프레임 간 누적 없음)
/// 시작값(직전 결과, 확대 변형) > 축소 화면 평행 이동 > 층별 타일 평행 이동 > 닮음·원근 맞춤
/// 직전 결과를 이어 쓰므로 시간 순서대로 호출 (나눠 실행하면 start에 직전 결과)
class CameraMotionEstimator {
  CameraMotionEstimator(this.reference, {CameraPose start = identityPose})
    : _coarseReference = ShiftPyramid.build(
        FrameWarper.shrink(reference, CameraMotionSettings.coarseFactor),
        null,
      ),
      _previous = start {
    final int split = (reference.height * CameraMotionSettings.layerSplitRatio)
        .floor();
    _farTiles = _texturedTiles(0, split);
    _groundTiles = _texturedTiles(split, reference.height);
  }

  final GrayFrame reference;
  final ShiftPyramid _coarseReference;
  late final List<_Tile> _farTiles;
  late final List<_Tile> _groundTiles;
  CameraPose _previous;

  // 기준 프레임 자신의 포즈 (움직임 없음)
  static const CameraPose identityPose = (
    far: PlaneTransform.identity,
    ground: PlaneTransform.identity,
  );

  // 차이를 재는 화소 간격 (px)
  static const int _differenceSampleStride = 2;

  CameraPose estimate(GrayFrame frame) {
    final PlaneTransform far = _estimateFarLayer(frame);
    // 지면: 시작값 2개(직전 층 차이 이어 붙이기, 먼 배경) 맞춤과 먼 배경 그대로 중 가장 잘 맞는 것
    PlaneTransform? ground;
    double groundDifference = double.infinity;
    for (final PlaneTransform fitted in <PlaneTransform>[
      _fit(
        frame,
        far.after(_previous.far.inverted).after(_previous.ground),
        _groundTiles,
        isPlane: true,
      ),
      _fit(frame, far, _groundTiles, isPlane: true),
      far,
    ]) {
      final double difference = _difference(frame, fitted);
      if (ground == null || difference < groundDifference) {
        ground = fitted;
        groundDifference = difference;
      }
    }
    return _previous = (far: far, ground: ground!);
  }

  /// 전체 움직임 시작값 > 먼 배경 타일 맞춤 (급격한 배율 변화는 오정합: 시작값 유지)
  PlaneTransform _estimateFarLayer(GrayFrame frame) {
    final PlaneTransform coarse = _coarse(frame);
    final PlaneTransform far = _fit(frame, coarse, _farTiles, isPlane: false);
    final double step = far.after(_previous.far.inverted).scale;
    return (step - 1).abs() > CameraMotionSettings.maximumStepScaleChange
        ? coarse
        : far;
  }

  PlaneTransform _coarse(GrayFrame frame) {
    const int factor = CameraMotionSettings.coarseFactor;
    final GrayFrame small = FrameWarper.shrink(frame, factor);
    PlaneTransform best = _previous.far;
    double bestCost = double.infinity;
    for (final double zoom in CameraMotionSettings.zoomGuesses) {
      final PlaneTransform guess = PlaneTransform.zoomAbout(
        zoom,
        frame.width / 2,
        frame.height / 2,
      ).after(_previous.far);
      final WarpedFrame warped = FrameWarper.warp(
        small,
        guess.scaledDown(factor),
        left: 0,
        top: 0,
        width: small.width,
        height: small.height,
      );
      final ShiftPyramid pyramid = ShiftPyramid.build(
        warped.frame,
        warped.outside,
      );
      final PlaneShift shift = PlaneShiftEstimator.estimate(
        _coarseReference,
        pyramid,
      );
      final double cost =
          _shiftedDifference(_coarseReference, warped, shift) *
          (zoom == 1 ? 1 : CameraMotionSettings.zoomGuessPenalty);
      if (cost < bestCost) {
        bestCost = cost;
        best = guess.after(
          PlaneTransform.translation(shift.x * factor, shift.y * factor),
        );
      }
    }
    return best;
  }

  /// 타일 남은 이동 측정 > 변환 보정, 반복
  PlaneTransform _fit(
    GrayFrame frame,
    PlaneTransform start,
    List<_Tile> tiles, {
    required bool isPlane,
  }) {
    PlaneTransform transform = start;
    const int side = CameraMotionSettings.tileSide;
    for (int round = 0; round < CameraMotionSettings.fitRounds; round++) {
      final List<TileShift> shifts = <TileShift>[];
      for (final _Tile tile in tiles) {
        final WarpedFrame warped = _warpTile(frame, transform, tile);
        if (warped.outsideRatio > CameraMotionSettings.maximumOutsideRatio) {
          continue;
        }
        final PlaneShift shift = PlaneShiftEstimator.estimate(
          tile.pyramid,
          ShiftPyramid.build(warped.frame, warped.outside),
        );
        shifts.add((
          x: tile.left + side / 2,
          y: tile.top + side / 2,
          dx: shift.x,
          dy: shift.y,
        ));
      }
      final PlaneTransform? correction = LayerTransformFitter.fit(
        shifts,
        isPlane: isPlane,
      );
      if (correction == null) break;
      transform = transform.after(correction);
    }
    return transform;
  }

  WarpedFrame _warpTile(
    GrayFrame frame,
    PlaneTransform transform,
    _Tile tile,
  ) => FrameWarper.warp(
    frame,
    transform,
    left: tile.left,
    top: tile.top,
    width: CameraMotionSettings.tileSide,
    height: CameraMotionSettings.tileSide,
  );

  /// 타일별 밝기 차 평균의 중앙값 (화면 밖으로 밀려난 타일이 많으면 무한대: 발산한 변환이 이기지 않게)
  double _difference(GrayFrame frame, PlaneTransform transform) {
    final List<double> differences = <double>[];
    for (final _Tile tile in _groundTiles) {
      final WarpedFrame warped = _warpTile(frame, transform, tile);
      differences.add(
        warped.outsideRatio > CameraMotionSettings.maximumOutsideRatio
            ? double.infinity
            : _shiftedDifference(tile.pyramid, warped, (x: 0, y: 0)),
      );
    }
    differences.sort();
    return differences.isEmpty
        ? double.infinity
        : differences[differences.length ~/ 2];
  }

  /// 겹치는 화소의 평균 차이 (화면 밖 제외, 화소당 상한: 움직이는 물체 억제)
  static double _shiftedDifference(
    ShiftPyramid reference,
    WarpedFrame warped,
    PlaneShift shift,
  ) {
    final GrayFrame from = reference.planes.first, to = warped.frame;
    final int dx = shift.x.round(), dy = shift.y.round();
    final int left = math.max(0, -dx), top = math.max(0, -dy);
    final int right = math.min(from.width, from.width - dx);
    final int bottom = math.min(from.height, from.height - dy);
    if (AlignKernels.isUsable &&
        to.width == from.width &&
        AlignKernelBounds.canCompare(
          fromLength: from.pixels.length,
          toLength: to.pixels.length < warped.outside.length
              ? to.pixels.length
              : warped.outside.length,
          width: from.width,
          span: (left: left, right: right, top: top, bottom: bottom),
          shiftX: dx,
          shiftY: dy,
          stride: _differenceSampleStride,
        ) &&
        AlignKernelBounds.holds(
          reference.masks.first,
          from.width,
          from.height,
        )) {
      // 기준 장 마스크는 전부 0 (제외 없이 만든 피라미드)
      return AlignKernels.costExcluded(
        from.pixels,
        to.pixels,
        reference.masks.first,
        warped.outside,
        from.width,
        left,
        right,
        top,
        bottom,
        dx,
        dy,
        _differenceSampleStride,
      );
    }
    int sum = 0, count = 0;
    for (int row = top; row < bottom; row += _differenceSampleStride) {
      for (
        int column = left;
        column < right;
        column += _differenceSampleStride
      ) {
        final int target = (row + dy) * to.width + column + dx;
        if (warped.outside[target] != 0) continue;
        sum += math.min(
          (from.pixels[row * from.width + column] - to.pixels[target]).abs(),
          PlaneShiftEstimator.maximumPixelDifference,
        );
        count++;
      }
    }
    return count == 0 ? double.infinity : sum / count;
  }

  /// 층 안에서 가로·세로 기울기가 모두 있는 타일 상위
  List<_Tile> _texturedTiles(int topLimit, int bottomLimit) {
    const int side = CameraMotionSettings.tileSide;
    final List<({int left, int top, int strength})> scored =
        <({int left, int top, int strength})>[];
    for (int top = topLimit; top + side <= bottomLimit; top += side) {
      for (int left = 0; left + side <= reference.width; left += side) {
        int horizontal = 0, vertical = 0;
        for (int row = top + 1; row < top + side - 1; row += 2) {
          for (int column = left + 1; column < left + side - 1; column += 2) {
            final int index = row * reference.width + column;
            horizontal +=
                (reference.pixels[index + 1] - reference.pixels[index - 1])
                    .abs();
            vertical +=
                (reference.pixels[index + reference.width] -
                        reference.pixels[index - reference.width])
                    .abs();
          }
        }
        scored.add((
          left: left,
          top: top,
          strength: math.min(horizontal, vertical),
        ));
      }
    }
    scored.sort(
      (
        ({int left, int top, int strength}) a,
        ({int left, int top, int strength}) b,
      ) => b.strength.compareTo(a.strength),
    );
    return <_Tile>[
      for (final ({int left, int top, int strength}) s in scored.take(
        CameraMotionSettings.tileCount,
      ))
        (
          left: s.left,
          top: s.top,
          pyramid: ShiftPyramid.build(_crop(s.left, s.top), null),
        ),
    ];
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
