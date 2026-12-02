import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 날짜 묶음 머리글: 날짜 + 그날 샷 개수 (작은 회색 글자)
class ShotDateGroupHeader extends StatelessWidget {
  const ShotDateGroupHeader({
    super.key,
    required this.dateLabel,
    required this.shotCount,
  });

  final String dateLabel;
  final int shotCount;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(
          left: BsSpacing.screenEdge,
          right: BsSpacing.screenEdge,
          top: BsSpacing.lg,
          bottom: BsSpacing.sm,
        ),
        child: Row(
          children: <Widget>[
            Text(dateLabel, style: BsTypography.sectionTitle),
            const SizedBox(width: BsSpacing.sm),
            Text(
              '$shotCount',
              style: BsTypography.caption.copyWith(
                color: BsColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
