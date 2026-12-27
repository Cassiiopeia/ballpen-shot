import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_haptics.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_label_fit.dart';
import 'bs_pressable.dart';
import 'bs_swap_transition.dart';

/// 알약 버튼 2크기: 주 행동 44, 줄 안 36(isCompact), 글자 크기는 같음
/// 채움 4가지: 주=흰 바탕 검은 글자(가벼운 햅틱), 보조=판 색 + 1px 선, 글자만(isTextOnly), 영상 위(isOnVideo). 위험 동작은 붉은 글자, 주 버튼이면 붉은 채움 + 흰 글자
class BsPillButton extends StatelessWidget {
  const BsPillButton({
    super.key,
    required this.label,
    this.semanticLabel,
    this.icon,
    required this.onPressed,
    this.isPrimary = false,
    this.isDestructive = false,
    this.isCompact = false,
    this.isDense = false,
    this.isExpanded = false,
    this.isTextOnly = false,
    this.hasBackground = true,
    this.isOnVideo = false,
    this.isLabelAnimated = false,
    this.isIconOnly = false,
  });

  final String label;
  // 화면 읽기 이름 (짧게 줄인 글자만으로 뜻이 모자랄 때, null: label)
  final String? semanticLabel;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final bool isDestructive;
  // 줄 안·머리 줄 버튼
  final bool isCompact;
  // 가로 여백을 줄임 (한 줄에 버튼이 여럿일 때, isCompact와 함께 씀)
  final bool isDense;
  // 부모 폭을 가득 채움 (화면·시트 하단 버튼)
  final bool isExpanded;
  // 채움 없이 글자만 (isPrimary와 함께 쓰지 않음)
  final bool isTextOnly;
  // false: 이미 바탕이 있는 판 위라 채움 없이 흰 글자
  final bool hasBackground;
  // 영상·사진 위: 검정 반투명 바탕 + 흰 글자 (밝은 하늘에서도 읽힘, #750)
  final bool isOnVideo;
  // 누를 때마다 글자가 바뀌는 버튼: 새 글자가 올라오며 바뀜
  final bool isLabelAnimated;
  // 좁은 줄: 글자를 빼고 아이콘만 둔 원형 (화면 읽기 이름은 label, icon 필수)
  final bool isIconOnly;

  /// 줄이지 않았을 때의 버튼 폭 (옆 안내가 들어갈 자리 계산용)
  double measureWidth(BuildContext context) {
    final double iconWidth = icon == null
        ? 0
        : BsSizes.iconSmall + (isCompact ? BsSpacing.xs : BsSpacing.sm);
    return BsLabelFit.measureWidth(context, label, BsTypography.label) +
        iconWidth +
        _horizontalPadding() * 2;
  }

  @override
  Widget build(BuildContext context) {
    final IconData? icon = this.icon;
    final Color foreground = _foregroundColor();
    return BsPressable(
      semanticLabel: semanticLabel ?? label,
      onPressed: onPressed,
      haptic: isPrimary ? BsHaptics.light : null,
      child: Container(
        constraints: BoxConstraints(
          minHeight: isCompact ? BsSizes.rowButtonHeight : BsSizes.buttonHeight,
        ),
        padding: EdgeInsets.symmetric(horizontal: _horizontalPadding()),
        decoration: BoxDecoration(
          color: _fillColor(),
          borderRadius: BorderRadius.circular(BsRadius.pill),
        ),
        // 선은 덧그림: 버튼 폭이 늘어 머리 줄이 접히지 않게
        foregroundDecoration: _isOutlined
            ? BoxDecoration(
                border: Border.all(color: BsColors.line),
                borderRadius: BorderRadius.circular(BsRadius.pill),
              )
            : null,
        child: Row(
          mainAxisSize: isExpanded ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: BsSizes.iconSmall, color: foreground),
              if (!isIconOnly)
                SizedBox(width: isCompact ? BsSpacing.xs : BsSpacing.sm),
            ],
            if (!isIconOnly)
              Flexible(
                child: isLabelAnimated
                    ? BsSwapTransition(
                        child: KeyedSubtree(
                          key: ValueKey<String>(label),
                          child: _buildLabel(foreground),
                        ),
                      )
                    : _buildLabel(foreground),
              ),
          ],
        ),
      ),
    );
  }

  /// 폭이 모자라면 줄임표 없이 글자를 줄임 (누름 영역 크기는 그대로, #960)
  Widget _buildLabel(Color foreground) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      label,
      maxLines: 1,
      style: BsTypography.label.copyWith(color: foreground),
    ),
  );

  double _horizontalPadding() {
    if (isIconOnly) return (BsSizes.rowButtonHeight - BsSizes.iconSmall) / 2;
    if (!isCompact) return BsSpacing.xl;
    return isDense ? BsSpacing.md : BsSpacing.lg;
  }

  Color _fillColor() {
    if (isPrimary) return isDestructive ? BsColors.danger : BsColors.accent;
    if (isOnVideo) return BsColors.videoOverlayFill;
    return _isOutlined ? BsColors.card : BsColors.transparent;
  }

  /// 보조 버튼: 채움이 있고 주 버튼·영상 위가 아님
  bool get _isOutlined =>
      !isPrimary && !isOnVideo && hasBackground && !isTextOnly;

  Color _foregroundColor() {
    if (isDestructive) {
      return isPrimary ? BsColors.onDanger : BsColors.danger;
    }
    if (isPrimary) return BsColors.onAccent;
    return isTextOnly ? BsColors.textSecondary : BsColors.textPrimary;
  }
}
