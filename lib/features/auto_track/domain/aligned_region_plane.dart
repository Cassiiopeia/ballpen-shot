import 'dart:typed_data';

import 'gray_frame.dart';
import 'plane_shift_estimator.dart';

/// 관심 영역 좌표로 정렬해 읽는 평면: 읽은 영역 화소 + 이동량 (쌍선형 보간, 밖은 0)
class AlignedRegionPlane {
  AlignedRegionPlane({
    required this.source,
    required int originX,
    required int originY,
    required PlaneShift shift,
  }) : _wholeX = (originX + shift.x).floor(),
       _wholeY = (originY + shift.y).floor(),
       _partX = originX + shift.x - (originX + shift.x).floor(),
       _partY = originY + shift.y - (originY + shift.y).floor();

  // 읽은 영역의 화소
  final GrayFrame source;
  // 관심 영역 (0, 0)이 읽은 영역에서 놓이는 위치: 정수부, 소수부
  final int _wholeX;
  final int _wholeY;
  final double _partX;
  final double _partY;

  /// 관심 영역의 사각 조각이 읽은 영역 안에 다 들어오는지 (카메라가 돌아 영역이 화면을 벗어난 프레임 거르기)
  bool isPatchInsideSource(int left, int top, int width, int height) =>
      left + _wholeX >= 0 &&
      top + _wholeY >= 0 &&
      left + width - 1 + _wholeX < source.width - 1 &&
      top + height - 1 + _wholeY < source.height - 1;

  /// 관심 영역의 사각 조각 > target에 행 우선으로 채움
  void copyPatch(int left, int top, int width, int height, Uint8List target) {
    final Uint8List pixels = source.pixels;
    final int sourceWidth = source.width, sourceHeight = source.height;
    final double topLeft = (1 - _partX) * (1 - _partY);
    final double topRight = _partX * (1 - _partY);
    final double bottomLeft = (1 - _partX) * _partY;
    final double bottomRight = _partX * _partY;
    for (int row = 0; row < height; row++) {
      final int sourceRow = top + row + _wholeY;
      int output = row * width;
      if (sourceRow < 0 || sourceRow >= sourceHeight - 1) {
        target.fillRange(output, output + width, 0);
        continue;
      }
      final int first = left + _wholeX;
      for (int column = 0; column < width; column++, output++) {
        final int sourceColumn = first + column;
        if (sourceColumn < 0 || sourceColumn >= sourceWidth - 1) {
          target[output] = 0;
          continue;
        }
        final int index = sourceRow * sourceWidth + sourceColumn;
        target[output] =
            (pixels[index] * topLeft +
                    pixels[index + 1] * topRight +
                    pixels[index + sourceWidth] * bottomLeft +
                    pixels[index + sourceWidth + 1] * bottomRight +
                    0.5)
                .toInt();
      }
    }
  }
}

/// 여러 장의 화소별 중앙값 (짝수 장이면 가운데 두 값의 평균, 소수점 버림)
abstract final class PlaneMedian {
  static Uint8List ofPatch(
    List<AlignedRegionPlane> planes,
    int left,
    int top,
    int width,
    int height,
  ) {
    final int count = planes.length;
    final List<Uint8List> patches = List<Uint8List>.generate(
      count,
      (_) => Uint8List(width * height),
    );
    for (final (int position, AlignedRegionPlane plane) in planes.indexed) {
      plane.copyPatch(left, top, width, height, patches[position]);
    }
    final Uint8List median = Uint8List(width * height);
    final Int32List sorted = Int32List(count);
    final int middle = count ~/ 2;
    for (int index = 0; index < median.length; index++) {
      // 삽입 정렬 (장수가 적음)
      for (int position = 0; position < count; position++) {
        final int brightness = patches[position][index];
        int slot = position;
        while (slot > 0 && sorted[slot - 1] > brightness) {
          sorted[slot] = sorted[slot - 1];
          slot--;
        }
        sorted[slot] = brightness;
      }
      median[index] = count.isOdd
          ? sorted[middle]
          : (sorted[middle - 1] + sorted[middle]) >> 1;
    }
    return median;
  }
}
