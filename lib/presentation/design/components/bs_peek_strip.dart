import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_edge_fade_scroll.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 옆으로 넘기는 카드 줄(1~2줄): 다음 칸이 늘 반만 보여 더 있음을 알림, 처음부터 고른 칸이 보임 (#1005)
/// 칸 순서는 위 > 아래 > 다음 열
class BsPeekStrip extends StatelessWidget {
  const BsPeekStrip({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.itemHeight,
    this.rowCount = 1,
    this.selectedIndex,
  });

  final int itemCount;
  final Widget Function(BuildContext context, int index, double width)
  itemBuilder;
  final double itemHeight;
  final int rowCount;
  final int? selectedIndex;

  // 가운데로 옮겼을 때 양쪽 끝에 남기는 칸의 비율 (왼쪽·오른쪽 0.75씩)
  static const double _edgeCardShare = 0.75;

  /// 보이는 폭 > 온전히 보이는 열 수 (최소 3)
  static int visibleColumnCount(double viewportWidth) => math.max(
    3,
    ((viewportWidth + BsSpacing.sm) / (BsSizes.presetCardWidth + BsSpacing.sm))
        .floor(),
  );

  /// 보이는 폭 > 칸 폭: 온전한 열 + 반 칸
  static double cardWidthFor(double viewportWidth) {
    final int columns = visibleColumnCount(viewportWidth);
    return (viewportWidth - columns * BsSpacing.sm) / (columns + 0.5);
  }

  /// 처음 위치: 고른 칸이 처음 화면에 다 보이면 0, 아니면 양쪽에 칸이 걸치게
  static double initialOffsetFor({
    required double viewportWidth,
    required int itemCount,
    required int rowCount,
    required int? selectedIndex,
  }) {
    if (selectedIndex == null) return 0;
    final int column = selectedIndex ~/ rowCount;
    if (column < visibleColumnCount(viewportWidth)) return 0;
    final double width = cardWidthFor(viewportWidth);
    final int columnCount = (itemCount / rowCount).ceil();
    final double contentWidth =
        columnCount * (width + BsSpacing.sm) - BsSpacing.sm;
    final double wanted =
        column * (width + BsSpacing.sm) - width * _edgeCardShare - BsSpacing.sm;
    return wanted.clamp(0, math.max(0, contentWidth - viewportWidth));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = cardWidthFor(constraints.maxWidth);
        return BsEdgeFadeScroll(
          initialOffset: initialOffsetFor(
            viewportWidth: constraints.maxWidth,
            itemCount: itemCount,
            rowCount: rowCount,
            selectedIndex: selectedIndex,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (int start = 0; start < itemCount; start += rowCount)
                Padding(
                  padding: EdgeInsets.only(
                    right: start + rowCount < itemCount ? BsSpacing.sm : 0,
                  ),
                  child: _buildColumn(context, start, width),
                ),
            ],
          ),
        );
      },
    );
  }

  /// 한 열: 시작 번호부터 줄 수만큼
  Widget _buildColumn(BuildContext context, int start, double width) => Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (
        int index = start;
        index < math.min(start + rowCount, itemCount);
        index++
      ) ...<Widget>[
        if (index > start) const SizedBox(height: BsSpacing.sm),
        SizedBox(
          width: width,
          height: itemHeight,
          child: BsScrollRevealTarget(
            isSelected: index == selectedIndex,
            child: itemBuilder(context, index, width),
          ),
        ),
      ],
    ],
  );
}
