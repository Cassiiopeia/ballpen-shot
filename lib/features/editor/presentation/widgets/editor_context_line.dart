import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 재생 탭 아래 한 줄의 배치: 좌우 가장자리 여백, 자식 순서대로 등장 지연
/// Spacer·Expanded·Flexible은 지연 없이 그대로 배치
/// isScrollable: 좁은 화면에서 자식이 넘치면 가로로 밀어 볼 수 있음 (이때 Spacer·Expanded·Flexible은 쓸 수 없음)
class EditorContextLine extends StatelessWidget {
  const EditorContextLine({
    super.key,
    required this.children,
    this.isScrollable = false,
  });

  final List<Widget> children;
  final bool isScrollable;

  @override
  Widget build(BuildContext context) {
    final Widget row = Row(
      mainAxisSize: isScrollable ? MainAxisSize.min : MainAxisSize.max,
      children: <Widget>[
        for (final (int childIndex, Widget child) in children.indexed)
          if (child is Spacer || child is Expanded || child is Flexible)
            child
          else
            Padding(
              padding: EdgeInsets.only(
                right: childIndex == children.length - 1 ? 0 : BsSpacing.xs,
              ),
              child: BsRiseIn(
                delay: BsMotion.staggerStep * childIndex,
                child: child,
              ),
            ),
      ],
    );
    if (!isScrollable) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
        child: row,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
      child: row,
    );
  }
}
