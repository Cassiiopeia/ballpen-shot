import 'dart:typed_data';

/// 이어진 화소 덩어리: 면적, 테두리 상자, 무게중심, 화소 위치
class PixelComponent {
  const PixelComponent({
    required this.area,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.centerX,
    required this.centerY,
    required this.pixelIndices,
  });

  final int area;
  final int left;
  final int top;
  // 포함 경계
  final int right;
  final int bottom;
  final double centerX;
  final double centerY;
  final Int32List pixelIndices;

  int get boxWidth => right - left + 1;
  int get boxHeight => bottom - top + 1;
}

/// 덩어리 찾기 결과: 덩어리 목록과 화소별 덩어리 번호(없으면 -1)
class PixelComponentMap {
  const PixelComponentMap({required this.components, required this.labels});

  final List<PixelComponent> components;
  final Int32List labels;
}

/// 0/1 마스크 > 8방향으로 이어진 덩어리 목록
abstract final class PixelComponentFinder {
  static PixelComponentMap find(Uint8List mask, int width, int height) {
    final Int32List labels = Int32List(mask.length)
      ..fillRange(0, mask.length, -1);
    final Int32List pending = Int32List(mask.length);
    final List<PixelComponent> components = <PixelComponent>[];
    for (int seedIndex = 0; seedIndex < mask.length; seedIndex++) {
      if (mask[seedIndex] == 0 || labels[seedIndex] >= 0) continue;
      final int label = components.length;
      int pendingCount = 0;
      int filledCount = 0;
      pending[pendingCount++] = seedIndex;
      labels[seedIndex] = label;
      int left = width, top = height, right = 0, bottom = 0;
      double columnSum = 0, rowSum = 0;
      // pending 앞쪽을 방문 완료 목록으로 재사용 (너비 우선)
      while (filledCount < pendingCount) {
        final int pixelIndex = pending[filledCount++];
        final int column = pixelIndex % width;
        final int row = pixelIndex ~/ width;
        if (column < left) left = column;
        if (column > right) right = column;
        if (row < top) top = row;
        if (row > bottom) bottom = row;
        columnSum += column;
        rowSum += row;
        for (int rowStep = -1; rowStep <= 1; rowStep++) {
          final int neighborRow = row + rowStep;
          if (neighborRow < 0 || neighborRow >= height) continue;
          for (int columnStep = -1; columnStep <= 1; columnStep++) {
            final int neighborColumn = column + columnStep;
            if (neighborColumn < 0 || neighborColumn >= width) continue;
            final int neighborIndex = neighborRow * width + neighborColumn;
            if (mask[neighborIndex] == 0 || labels[neighborIndex] >= 0) {
              continue;
            }
            labels[neighborIndex] = label;
            pending[pendingCount++] = neighborIndex;
          }
        }
      }
      components.add(
        PixelComponent(
          area: pendingCount,
          left: left,
          top: top,
          right: right,
          bottom: bottom,
          centerX: columnSum / pendingCount,
          centerY: rowSum / pendingCount,
          pixelIndices: Int32List.fromList(pending.sublist(0, pendingCount)),
        ),
      );
    }
    return PixelComponentMap(components: components, labels: labels);
  }
}
