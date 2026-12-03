import 'dart:math' as math;
import 'dart:typed_data';

/// 원판(타원 구조 요소) 열림: 침식 > 팽창. 그보다 작은 밝은 물체가 지워진 배경
/// 원판 = 줄마다 폭이 다른 가로 선분: 선분 폭별 가로 최소(최대)를 만든 뒤 세로로 합침
abstract final class EllipticalOpening {
  static Uint8List open(Uint8List source, int width, int height, int radius) =>
      _spread(
        _spread(source, width, height, radius, true),
        width,
        height,
        radius,
        false,
      );

  /// 세로 거리 > 원판 가로 반폭
  static List<int> _halfWidths(int radius) => <int>[
    for (int offset = 0; offset <= radius; offset++)
      math.sqrt(radius * radius - offset * offset).round(),
  ];

  static Uint8List _spread(
    Uint8List source,
    int width,
    int height,
    int radius,
    bool isMinimum,
  ) {
    // 반폭 0..radius의 가로 극값: 앞 폭의 결과에서 한 칸씩 넓힘
    final List<Uint8List> byHalfWidth = <Uint8List>[source];
    for (int half = 1; half <= radius; half++) {
      final Uint8List narrower = byHalfWidth.last;
      final Uint8List wider = Uint8List.fromList(narrower);
      for (int row = 0; row < height; row++) {
        final int start = row * width;
        for (int column = 0; column < width; column++) {
          int best = wider[start + column];
          // 반폭 1은 양옆 원본, 그 이상은 앞 폭 결과의 양옆 (겹쳐서 빈틈 없음)
          if (column > 0) {
            final int left = narrower[start + column - 1];
            if (isMinimum ? left < best : left > best) best = left;
          }
          if (column < width - 1) {
            final int right = narrower[start + column + 1];
            if (isMinimum ? right < best : right > best) best = right;
          }
          wider[start + column] = best;
        }
      }
      byHalfWidth.add(wider);
    }
    final List<int> halfWidths = _halfWidths(radius);
    final Uint8List spread = Uint8List.fromList(byHalfWidth[halfWidths[0]]);
    for (int offset = 1; offset <= radius; offset++) {
      final Uint8List line = byHalfWidth[halfWidths[offset]];
      for (final int direction in <int>[-offset, offset]) {
        final int first = math.max(0, -direction) * width;
        final int end = math.min(height, height - direction) * width;
        final int jump = direction * width;
        for (int index = first; index < end; index++) {
          final int other = line[index + jump];
          if (isMinimum ? other < spread[index] : other > spread[index]) {
            spread[index] = other;
          }
        }
      }
    }
    return spread;
  }
}
