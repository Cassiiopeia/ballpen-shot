import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';

/// 칸 딱지: 그림 위에 얹는 작은 어두운 알약. 아이콘이나 확인 필요 점 > 짧은 라벨 (칸보다 넓으면 통째로 축소)
class BsTileBadge extends StatelessWidget {
  const BsTileBadge({
    super.key,
    required this.label,
    this.icon,
    this.isDanger = false,
    this.hasAttentionDot = false,
  });

  final String label;
  final IconData? icon;
  final bool isDanger;
  // 사용자가 확인할 것이 있는 상태: 아이콘 대신 호박색 점
  final bool hasAttentionDot;

  @override
  Widget build(BuildContext context) {
    final IconData? icon = this.icon;
    final Color contentColor = isDanger
        ? BsColors.danger
        : BsColors.textPrimary;
    final Widget badge = DecoratedBox(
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
            if (hasAttentionDot) ...<Widget>[
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: BsColors.attentionDot,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(dimension: BsSizes.tileBadgeDot),
              ),
              const SizedBox(width: BsSpacing.xs),
            ],
            if (icon != null) ...<Widget>[
              Icon(icon, size: BsSizes.tileBadgeIcon, color: contentColor),
              const SizedBox(width: BsSpacing.xs),
            ],
            Text(
              label,
              maxLines: 1,
              style: BsTypography.caption.copyWith(
                color: contentColor,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
    // 칸보다 넓으면 말줄임 대신 딱지째 줄여 글자를 모두 보임
    return FittedBox(fit: BoxFit.scaleDown, child: badge);
  }
}
