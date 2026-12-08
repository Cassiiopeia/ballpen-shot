import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import 'bs_panel.dart';

/// 줄 묶음 판: 판 하나에 줄 여러 개, 줄 사이 구분선은 글 시작선부터
class BsCardGroup extends StatelessWidget {
  const BsCardGroup({
    super.key,
    required this.children,
    this.style = BsSurfaceStyle.panel,
    this.radius = BsRadius.card,
  });

  final List<Widget> children;
  // 시트 안에서는 raised
  final BsSurfaceStyle style;
  // 안쪽 판을 품으면 cardLarge
  final double radius;

  @override
  Widget build(BuildContext context) {
    return BsPanel(
      style: style,
      radius: radius,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (int index, Widget row) in children.indexed) ...<Widget>[
            if (index > 0) const _CardRowDivider(),
            row,
          ],
        ],
      ),
    );
  }
}

class _CardRowDivider extends StatelessWidget {
  const _CardRowDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: BsSpacing.cardInset),
      child: SizedBox(
        height: BsSizes.borderWidth,
        child: ColoredBox(color: BsColors.separatorLine),
      ),
    );
  }
}
