import 'dart:typed_data';

import 'gray_frame.dart';

/// 흔들림 보정된 프레임과 그때의 이동량(픽셀)
class AlignedFrame {
  const AlignedFrame({
    required this.frame,
    required this.shiftX,
    required this.shiftY,
  });

  final GrayFrame frame;
  final int shiftX;
  final int shiftY;
}

/// 흔들림 보정: 기준 프레임과의 정수 픽셀 이동량 추정 > 그만큼 되돌린 프레임
/// 표본 간격마다 절대차 합을 비교하며 직전 이동량에서 한 칸씩 내려감
abstract final class CameraShiftEstimator {
  // 보정 가능한 최대 이동량 (픽셀)
  static const int maximumShiftPixels = 6;
  // 절대차 합 표본 간격 (픽셀)
  static const int sampleStridePixels = 4;
  // 한 프레임에서 이동량을 옮겨 보는 최대 횟수
  static const int maximumSearchSteps = 8;

  static AlignedFrame align({
    required GrayFrame frame,
    required Uint8List referencePixels,
    int startShiftX = 0,
    int startShiftY = 0,
  }) {
    int shiftX = startShiftX;
    int shiftY = startShiftY;
    for (int step = 0; step < maximumSearchSteps; step++) {
      int bestShiftX = shiftX;
      int bestShiftY = shiftY;
      int bestDifference = _sumAbsoluteDifference(
        frame,
        referencePixels,
        shiftX,
        shiftY,
      );
      for (int stepX = -1; stepX <= 1; stepX++) {
        for (int stepY = -1; stepY <= 1; stepY++) {
          final int candidateX = shiftX + stepX;
          final int candidateY = shiftY + stepY;
          if ((stepX == 0 && stepY == 0) ||
              candidateX.abs() > maximumShiftPixels ||
              candidateY.abs() > maximumShiftPixels) {
            continue;
          }
          final int difference = _sumAbsoluteDifference(
            frame,
            referencePixels,
            candidateX,
            candidateY,
          );
          if (difference < bestDifference) {
            bestDifference = difference;
            bestShiftX = candidateX;
            bestShiftY = candidateY;
          }
        }
      }
      if (bestShiftX == shiftX && bestShiftY == shiftY) break;
      shiftX = bestShiftX;
      shiftY = bestShiftY;
    }
    if (shiftX == 0 && shiftY == 0) {
      return AlignedFrame(frame: frame, shiftX: 0, shiftY: 0);
    }
    return AlignedFrame(
      frame: frame.withPixels(_shiftBack(frame, shiftX, shiftY)),
      shiftX: shiftX,
      shiftY: shiftY,
    );
  }

  static int _sumAbsoluteDifference(
    GrayFrame frame,
    Uint8List referencePixels,
    int shiftX,
    int shiftY,
  ) {
    const int margin = maximumShiftPixels + 1;
    final Uint8List pixels = frame.pixels;
    int sum = 0;
    for (
      int row = margin;
      row < frame.height - margin;
      row += sampleStridePixels
    ) {
      final int referenceRowStart = row * frame.width;
      final int shiftedRowStart = (row + shiftY) * frame.width + shiftX;
      for (
        int column = margin;
        column < frame.width - margin;
        column += sampleStridePixels
      ) {
        final int difference =
            pixels[shiftedRowStart + column] -
            referencePixels[referenceRowStart + column];
        sum += difference < 0 ? -difference : difference;
      }
    }
    return sum;
  }

  /// 이동량만큼 되돌린 화소 (영상 밖은 가장자리 값)
  static Uint8List _shiftBack(GrayFrame frame, int shiftX, int shiftY) {
    final Uint8List aligned = Uint8List(frame.pixels.length);
    for (int row = 0; row < frame.height; row++) {
      final int sourceRow = (row + shiftY).clamp(0, frame.height - 1);
      for (int column = 0; column < frame.width; column++) {
        final int sourceColumn = (column + shiftX).clamp(0, frame.width - 1);
        aligned[row * frame.width + column] =
            frame.pixels[sourceRow * frame.width + sourceColumn];
      }
    }
    return aligned;
  }
}
