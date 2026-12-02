import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_progress_spinner.dart';

/// 칸 딱지: 그림 위에 얹는 작은 어두운 알약. 진행 원·아이콘 > 짧은 라벨
class BsTileBadge extends StatelessWidget {
  const BsTileBadge({
    super.key,
    required this.label,
    this.progress,
    this.icon,
    this.isDanger = false,
  });

  final String label;
  // 0..1, 있으면 앞에 진행 원 표시
  final double? progress;
  final IconData? icon;
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final double? progress = this.progress;
    final IconData? icon = this.icon;
    final Color contentColor = isDanger
        ? BsColors.danger
        : BsColors.textPrimary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: BsColors.scrim,
        borderRadius: BorderRadius.circular(BsRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BsSpacing.sm,
          vertical: BsSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (progress != null) ...<Widget>[
              BsProgressSpinner(
                progress: progress,
                dimension: BsSizes.tileBadgeIcon,
              ),
              const SizedBox(width: BsSpacing.xs),
            ],
            if (icon != null) ...<Widget>[
              Icon(icon, size: BsSizes.tileBadgeIcon, color: contentColor),
              const SizedBox(width: BsSpacing.xs),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BsTypography.caption.copyWith(
                  color: contentColor,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
