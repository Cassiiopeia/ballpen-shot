import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 아래 떠 있는 요소의 바탕: 위는 배경색으로 옅어지고 요소 뒤는 단색 (요소 사이로 격자가 비치지 않음, #556)
class BsBottomScrim extends StatelessWidget {
  const BsBottomScrim({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IgnorePointer(
          child: Container(
            height: BsSpacing.xl,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  BsColors.background.withValues(alpha: 0),
                  BsColors.background,
                ],
              ),
            ),
          ),
        ),
        ColoredBox(
          color: BsColors.background,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              BsSpacing.screenEdge,
              0,
              BsSpacing.screenEdge,
              BsSpacing.screenEdge,
            ),
            child: child,
          ),
        ),
      ],
    );
  }
}
