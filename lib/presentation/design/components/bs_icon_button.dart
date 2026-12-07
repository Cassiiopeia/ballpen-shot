import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import 'bs_pressable.dart';
import 'bs_surface.dart';

/// 아이콘 버튼: 44 원형, 영상 위 검정 반투명 바탕 선택 가능, 켜진 상태는 가는 흰 고리 + 약한 glow, 위험 동작은 붉은 아이콘
class BsIconButton extends StatelessWidget {
  const BsIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.hasBackground = true,
    this.isSelected,
    this.isDestructive = false,
  });

  static const BsSurfaceStyle _selectedStyle = BsSurfaceStyle(
    fillColor: BsColors.videoOverlayFill,
    borderColor: BsColors.selectionRingSoft,
  );

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final bool hasBackground;
  // null: 켜고 끄는 개념이 없는 버튼
  final bool? isSelected;
  // 삭제처럼 되돌리기 전까지 사라지는 동작
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final bool isOn = isSelected ?? false;
    final Widget iconBox = SizedBox.square(
      dimension: BsSizes.iconButton,
      child: Icon(
        icon,
        size: BsSizes.icon,
        color: isDestructive ? BsColors.danger : BsColors.textPrimary,
      ),
    );
    return BsPressable(
      semanticLabel: semanticLabel,
      isSelected: isSelected,
      onPressed: onPressed,
      child: hasBackground || isOn
          ? BsSurface(
              isCircle: true,
              style: isOn ? _selectedStyle : BsSurfaceStyle.videoOverlay,
              glow: isOn ? BsGlow.selectionRing : const <BoxShadow>[],
              child: iconBox,
            )
          : iconBox,
    );
  }
}
