import 'dart:math' as math;

/// 선택 줄 배치 결과: 칸 폭 목록, 모든 칸이 함께 쓰는 글자 축소 비율
class BsSegmentLayout {
  const BsSegmentLayout({required this.cellWidths, required this.labelScale});

  /// 균등 폭 > 글자가 하한보다 작아지면 글자 길이에 비례한 폭
  /// contentWidths: 칸 내용 폭 (글자 칸은 줄이기 전 글자 폭, 아이콘 칸은 아이콘 크기)
  factory BsSegmentLayout.resolve({
    required double rowWidth,
    required double cellPadding,
    required List<double> contentWidths,
    required List<bool> isIconCells,
    required double minimumLabelScale,
  }) {
    final int cellCount = contentWidths.length;
    final double equalWidth = rowWidth / cellCount;
    double labelWidthTotal = 0;
    double longestLabelWidth = 0;
    double iconWidthTotal = 0;
    for (int index = 0; index < cellCount; index++) {
      if (isIconCells[index]) {
        iconWidthTotal += contentWidths[index];
      } else {
        labelWidthTotal += contentWidths[index];
        longestLabelWidth = math.max(longestLabelWidth, contentWidths[index]);
      }
    }
    final double equalScale = longestLabelWidth <= 0
        ? 1
        : math.min(1, (equalWidth - cellPadding * 2) / longestLabelWidth);
    if (equalScale >= minimumLabelScale) {
      return BsSegmentLayout(
        cellWidths: List<double>.filled(cellCount, equalWidth),
        labelScale: equalScale,
      );
    }
    // 비례 배치: 줄인 글자 + 여백 만큼 주고 남는 폭은 똑같이 나눔
    final double labelSpace = rowWidth - iconWidthTotal;
    final double scale = math.min(
      1,
      math.max(0, labelSpace - cellPadding * 2 * cellCount) / labelWidthTotal,
    );
    final List<double> fittedWidths = <double>[
      for (int index = 0; index < cellCount; index++)
        contentWidths[index] * (isIconCells[index] ? 1 : scale) +
            cellPadding * 2,
    ];
    final double spareWidth =
        rowWidth -
        fittedWidths.fold<double>(0, (double sum, double width) => sum + width);
    return BsSegmentLayout(
      cellWidths: <double>[
        for (final double width in fittedWidths) width + spareWidth / cellCount,
      ],
      labelScale: scale,
    );
  }

  final List<double> cellWidths;
  final double labelScale;

  /// 칸의 왼쪽 끝 위치
  double toCellLeft(int cellIndex) => cellWidths
      .take(cellIndex)
      .fold<double>(0, (double sum, double width) => sum + width);
}
