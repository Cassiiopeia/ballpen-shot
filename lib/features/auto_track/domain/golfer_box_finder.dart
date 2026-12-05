import 'dart:math' as math;
import 'dart:typed_data';

import 'foot_roi_settings.dart';
import 'gray_frame.dart';
import 'gray_image_operations.dart';
import 'pixel_component.dart';
import 'plane_shift_estimator.dart';

/// 골퍼 외곽 상자 (저해상도 px, 오른쪽·아래는 미포함)
typedef GolferBox = ({int left, int top, int width, int height});

/// 골퍼 찾기: 정렬한 저해상도 프레임 차이 누적 > 반복해서 움직인 화소 > 가장 큰 덩어리
abstract final class GolferBoxFinder {
  /// frames와 shifts는 같은 순서. 움직인 덩어리가 없으면 null
  /// isCameraFollowing: 공을 따라 빠르게 도는 촬영이면 정렬로 채운 가장자리 띠를 뺌
  static GolferBox? find(
    List<GrayFrame> frames,
    List<PlaneShift> shifts, {
    bool isCameraFollowing = false,
  }) {
    final int width = frames.first.width, height = frames.first.height;
    final Uint8List motionCount = Uint8List(width * height);
    Uint8List? previous;
    for (final (int position, GrayFrame frame) in frames.indexed) {
      final Uint8List aligned = _align(frame, shifts[position]);
      if (previous != null) {
        _countMotion(previous, aligned, width, height, motionCount);
      }
      previous = aligned;
    }
    final Uint8List moved = Uint8List(width * height);
    for (int index = 0; index < moved.length; index++) {
      moved[index] = motionCount[index] >= FootRoiSettings.minimumMotionCount
          ? 255
          : 0;
    }
    if (isCameraFollowing) _clearPulledInEdges(moved, width, height, shifts);
    return _largestBox(_close(moved, width, height), width, height);
  }

  /// 정렬 때 화면 밖을 가장자리 값으로 채운 띠 지우기 (카메라가 돌면 이 띠가 가장 큰 움직임 덩어리가 됨, #228)
  static void _clearPulledInEdges(
    Uint8List moved,
    int width,
    int height,
    List<PlaneShift> shifts,
  ) {
    // 띠 폭 (px): 왼쪽 = 가장 큰 음의 x 이동, 오른쪽 = 가장 큰 양의 x 이동 (위아래도 같은 방식, 보간 이웃 1칸 포함)
    int leftBand = 0, rightBand = 0, topBand = 0, bottomBand = 0;
    for (final PlaneShift shift in shifts) {
      leftBand = math.max(leftBand, (-shift.x).ceil());
      rightBand = math.max(rightBand, shift.x.floor() + 1);
      topBand = math.max(topBand, (-shift.y).ceil());
      bottomBand = math.max(bottomBand, shift.y.floor() + 1);
    }
    for (int row = 0; row < height; row++) {
      final bool isEdgeRow = row < topBand || row >= height - bottomBand;
      for (int column = 0; column < width; column++) {
        if (isEdgeRow || column < leftBand || column >= width - rightBand) {
          moved[row * width + column] = 0;
        }
      }
    }
  }

  /// 이동량만큼 되돌린 평면 (쌍선형 보간, 밖은 가장자리 값)
  static Uint8List _align(GrayFrame frame, PlaneShift shift) {
    final int width = frame.width, height = frame.height;
    final Uint8List aligned = Uint8List(width * height);
    final int wholeX = shift.x.floor(), wholeY = shift.y.floor();
    final double partX = shift.x - wholeX, partY = shift.y - wholeY;
    for (int row = 0; row < height; row++) {
      final int above = (row + wholeY).clamp(0, height - 1) * width;
      final int below = (row + wholeY + 1).clamp(0, height - 1) * width;
      for (int column = 0; column < width; column++) {
        final int left = (column + wholeX).clamp(0, width - 1);
        final int right = (column + wholeX + 1).clamp(0, width - 1);
        final double upper =
            frame.pixels[above + left] * (1 - partX) +
            frame.pixels[above + right] * partX;
        final double lower =
            frame.pixels[below + left] * (1 - partX) +
            frame.pixels[below + right] * partX;
        aligned[row * width + column] = (upper * (1 - partY) + lower * partY)
            .round();
      }
    }
    return aligned;
  }

  /// 차이 > 5x5 가우시안(1-4-6-4-1) > 문턱을 넘은 화소의 횟수 누적
  static void _countMotion(
    Uint8List previous,
    Uint8List current,
    int width,
    int height,
    Uint8List motionCount,
  ) {
    final Int32List across = Int32List(width * height);
    for (int row = 0; row < height; row++) {
      final int start = row * width;
      int differenceAt(int column) {
        final int index = start + column.clamp(0, width - 1);
        return (previous[index] - current[index]).abs();
      }

      for (int column = 0; column < width; column++) {
        across[start + column] =
            differenceAt(column - 2) +
            4 * differenceAt(column - 1) +
            6 * differenceAt(column) +
            4 * differenceAt(column + 1) +
            differenceAt(column + 2);
      }
    }
    const int threshold = FootRoiSettings.motionThreshold * 256 + 128;
    for (int row = 0; row < height; row++) {
      final int farAbove = math.max(row - 2, 0) * width;
      final int above = math.max(row - 1, 0) * width;
      final int center = row * width;
      final int below = math.min(row + 1, height - 1) * width;
      final int farBelow = math.min(row + 2, height - 1) * width;
      for (int column = 0; column < width; column++) {
        final int blurred =
            across[farAbove + column] +
            4 * across[above + column] +
            6 * across[center + column] +
            4 * across[below + column] +
            across[farBelow + column];
        if (blurred >= threshold && motionCount[center + column] < 255) {
          motionCount[center + column]++;
        }
      }
    }
  }

  /// 사각 닫힘: 반전 > 열림 > 반전
  static Uint8List _close(Uint8List mask, int width, int height) {
    Uint8List invert(Uint8List source) =>
        Uint8List.fromList(<int>[for (final int pixel in source) 255 - pixel]);
    return invert(
      GrayImageOperations.openWithSquare(
        invert(mask),
        width,
        height,
        FootRoiSettings.motionCloseRadius,
      ),
    );
  }

  static GolferBox? _largestBox(Uint8List mask, int width, int height) {
    PixelComponent? largest;
    for (final PixelComponent component in PixelComponentFinder.find(
      mask,
      width,
      height,
    ).components) {
      if (largest == null || component.area > largest.area) largest = component;
    }
    if (largest == null) return null;
    return (
      left: largest.left,
      top: largest.top,
      width: largest.boxWidth,
      height: largest.boxHeight,
    );
  }
}
