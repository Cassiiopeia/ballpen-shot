import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 옵션 띠 한 줄: 선택지가 많으면 가로 스크롤, 적으면 폭을 똑같이 나눔
class EditorOptionRow extends StatelessWidget {
  const EditorOptionRow({
    super.key,
    required this.children,
    this.isScrollable = false,
  });

  final List<Widget> children;
  final bool isScrollable;

  static const EdgeInsets _rowPadding = EdgeInsets.symmetric(
    horizontal: BsSpacing.md,
  );

  @override
  Widget build(BuildContext context) {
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

  List<Widget> _withGaps(List<Widget> rowChildren) {
    return <Widget>[
      for (final (int childIndex, Widget child) in rowChildren.indexed) ...[
        if (childIndex > 0) const SizedBox(width: BsSpacing.sm),
        child,
      ],
    ];
  }
}
