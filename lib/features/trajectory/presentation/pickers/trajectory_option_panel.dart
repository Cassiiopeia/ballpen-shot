import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_lock_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 선 고르기 구역: 제목(잠긴 구역은 자물쇠) + 내용 판
class TrajectoryOptionPanel extends StatelessWidget {
  const TrajectoryOptionPanel({
    super.key,
    required this.title,
    required this.child,
    this.isLocked = false,
  });

  // 구역 이름
  static const String presetTitle = '선 모양';
  static const String colorTitle = '색';
  static const String thicknessTitle = '두께';
  static const String tailTitle = '꼬리';

  final String title;
  final Widget child;
  final bool isLocked;

  /// 구역 제목 (잠긴 구역은 옆에 자물쇠)
  static Widget buildTitle(String title, {required bool isLocked}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(title, style: BsTypography.sectionTitle),
      if (isLocked) ...<Widget>[
        const SizedBox(width: BsSpacing.xs),
        const BsLockMark(),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    return BsPanel(
      padding: const EdgeInsets.all(BsSpacing.cardInset),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            buildTitle(title, isLocked: isLocked),
            const SizedBox(height: BsSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}
