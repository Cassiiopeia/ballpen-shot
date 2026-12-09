import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 타구 줄 안내·버튼 배치: 좌우 여백(영상 위 줄 바깥 여백 sm과 합쳐 화면 가장자리 여백), 자식 순서대로 등장 지연
/// Spacer·Expanded·Flexible은 지연 없이 그대로 배치
class EditorContextLine extends StatelessWidget {
  const EditorContextLine({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.sm),
      child: Row(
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
      ),
    );
  }
}
