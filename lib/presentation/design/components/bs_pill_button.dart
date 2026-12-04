import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';

/// 버튼: 주=흰 바탕 검은 글자 + glow, 보조=1px 선 투명, 위험=붉은 글자
/// 글자만 보이는 버튼(isTextOnly)은 대화상자의 되돌리기·위험 동작용
class BsPillButton extends StatelessWidget {
  const BsPillButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.isPrimary = false,
    this.isDestructive = false,
    this.isCompact = false,
    this.isDense = false,
    this.isExpanded = false,
    this.isTextOnly = false,
    this.isFloating = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final bool isDestructive;
  // 낮은 높이 + 작은 글자 + 알약 모양 (위 줄, 머리 줄용)
  final bool isCompact;
  // 가로 여백을 줄임 (한 줄에 버튼이 여럿일 때, isCompact와 함께 씀)
  final bool isDense;
  // 부모 폭을 가득 채움 (대화상자 하단 버튼)
  final bool isExpanded;
  // 채움·선 없이 글자만 (isPrimary와 함께 쓰지 않음)
  final bool isTextOnly;
  // 아래 떠 있는 주 버튼: 작업 줄·분석 줄과 같은 높이·모서리
  final bool isFloating;

  @override
  Widget build(BuildContext context) {
    final IconData? icon = this.icon;
    final Color foreground = _foregroundColor();
    final TextStyle labelStyle = isCompact
        ? BsTypography.label
        : BsTypography.body;
    final bool isOutlined = !isPrimary && !isTextOnly;
    return BsPressable(
      semanticLabel: label,
      onPressed: onPressed,
      child: Container(
        height: _height(),
        padding: EdgeInsets.symmetric(horizontal: _horizontalPadding()),
        decoration: BoxDecoration(
          color: isPrimary ? BsColors.accent : BsColors.transparent,
          borderRadius: BorderRadius.circular(_radius()),
          border: Border.all(
            color: isOutlined ? BsColors.separatorLine : BsColors.transparent,
            width: BsSizes.borderWidth,
          ),
          boxShadow: isPrimary ? BsGlow.primaryButton : const <BoxShadow>[],
        ),
        child: Row(
          mainAxisSize: isExpanded ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: BsSizes.iconSmall, color: foreground),
              SizedBox(width: isCompact ? BsSpacing.xs : BsSpacing.sm),
            ],
            // 폭이 모자라면 글자를 줄임표로 줄임
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _height() {
    if (isFloating) return BsSizes.floatingBarHeight;
    return isCompact ? BsSizes.compactPillHeight : BsSizes.pillButtonHeight;
  }

  double _radius() {
    if (isFloating) return BsRadius.floating;
    return isCompact ? BsRadius.pill : BsRadius.md;
  }

  double _horizontalPadding() {
    if (!isCompact) return BsSpacing.xl;
    return isDense ? BsSpacing.md : BsSpacing.lg;
  }

  Color _foregroundColor() {
    if (isDestructive) return BsColors.danger;
    if (isPrimary) return BsColors.onAccent;
    return isTextOnly ? BsColors.textSecondary : BsColors.textPrimary;
  }
}
