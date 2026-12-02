import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 옵션 띠 한 줄: 선택지가 많으면 가로 스크롤, 적으면 폭을 똑같이 나눔
/// peekingChildCount를 주면 그 개수만큼만 보이게 폭을 맞춰 마지막 칸이 잘려 보임
class EditorOptionRow extends StatelessWidget {
  const EditorOptionRow({
    super.key,
    required this.children,
    this.isScrollable = false,
    this.peekingChildCount,
  });

  final List<Widget> children;
  final bool isScrollable;

  // 스크롤할 때 한 화면에 보이는 칸 수 (소수 부분만큼 다음 칸이 걸쳐 보임)
  final double? peekingChildCount;

  // 칸이 넘칠 때 옵션 패널 공통 칸 수 (마지막 칸이 반쯤 걸쳐 보임)
  static const double scrollablePeekingChildCount = 4.5;

  static const EdgeInsets _rowPadding = EdgeInsets.symmetric(
    horizontal: BsSpacing.md,
  );

  @override
  Widget build(BuildContext context) {
    final double? peekingChildCount = this.peekingChildCount;
    if (isScrollable && peekingChildCount != null) {
      return LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          return _buildPeekingRow(constraints.maxWidth, peekingChildCount);
        },
      );
    }
    if (isScrollable) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: _rowPadding,
        child: Row(children: _withGaps(children)),
      );
    }
    return Padding(
      padding: _rowPadding,
      child: Row(
        children: _withGaps(<Widget>[
          for (final Widget child in children) Expanded(child: child),
        ]),
      ),
    );
  }

  /// 띠 폭 > 칸 폭 계산. 최소 폭으로 전부 들어가면 스크롤 없이 똑같이 나눔
  Widget _buildPeekingRow(double rowWidth, double peekingChildCount) {
    final double fittingWidth =
        _rowPadding.horizontal +
        children.length * BsSizes.optionTileHeight +
        (children.length - 1) * BsSpacing.sm;
    if (fittingWidth <= rowWidth) {
      return Padding(
        padding: _rowPadding,
        child: Row(
          children: _withGaps(<Widget>[
            for (final Widget child in children) Expanded(child: child),
          ]),
        ),
      );
    }
    final double childWidth =
        (rowWidth -
            _rowPadding.left -
            peekingChildCount.floor() * BsSpacing.sm) /
        peekingChildCount;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: _rowPadding,
      child: Row(
        children: _withGaps(<Widget>[
          for (final Widget child in children)
            SizedBox(width: childWidth, child: child),
        ]),
      ),
    );
  }

  List<Widget> _withGaps(List<Widget> rowChildren) {
    return <Widget>[
      for (final (int childIndex, Widget child) in rowChildren.indexed) ...[
        if (childIndex > 0) const SizedBox(width: BsSpacing.sm),
        child,
      ],
    ];
  }
}
