import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import 'bs_pressable.dart';
import 'bs_surface.dart';
import 'bs_swap_transition.dart';

/// 아이콘 버튼: 보이는 44 원형, 영상 위(검정 반투명 바탕 선택)·화면 상단(isOutlinedCircle, 옅은 테두리)
/// 켜진 상태는 가는 흰 고리 + 약한 glow, 위험 동작은 붉은 아이콘
class BsIconButton extends StatelessWidget {
  const BsIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.hasBackground = true,
    this.isOutlinedCircle = false,
    this.isSelected,
    this.isDestructive = false,
  });

  static const BsSurfaceStyle _selectedStyle = BsSurfaceStyle(
    fillColor: BsColors.videoOverlayFill,
    borderColor: BsColors.selectionRingSoft,
  );
  static const BsSurfaceStyle _outlinedCircleStyle = BsSurfaceStyle(
    fillColor: BsColors.card,
    borderColor: BsColors.separatorLine,
  );

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final bool hasBackground;
  final bool isOutlinedCircle;
  // null: 켜고 끄는 개념이 없는 버튼
  final bool? isSelected;
  // 삭제처럼 되돌리기 전까지 사라지는 동작
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final bool isOn = isSelected ?? false;
    final Widget iconBox = SizedBox.square(
      dimension: BsSizes.iconButton,
      // 상태가 바뀌어 아이콘이 달라지면 튀어나오며 바뀜
      child: BsSwapTransition(
        child: Icon(
          icon,
          key: ValueKey<IconData>(icon),
          size: BsSizes.icon,
          color: isDestructive ? BsColors.danger : BsColors.textPrimary,
        ),
      ),
    );
    return BsPressable(
      semanticLabel: semanticLabel,
      isSelected: isSelected,
      onPressed: onPressed,
      child: hasBackground || isOn || isOutlinedCircle
          ? BsSurface(
              isCircle: true,
              style: _resolveStyle(isOn),
              glow: isOn ? BsGlow.selectionRing : const <BoxShadow>[],
              child: iconBox,
            )
          : iconBox,
    );
  }

  BsSurfaceStyle _resolveStyle(bool isOn) {
    if (isOn) return _selectedStyle;
    return isOutlinedCircle
        ? _outlinedCircleStyle
        : BsSurfaceStyle.videoOverlay;
  }
}
