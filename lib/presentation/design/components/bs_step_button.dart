import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import '../tokens/bs_typography.dart';
import 'bs_pressable.dart';
import 'bs_surface.dart';

/// 단계 조절 버튼: 1px 선 사각 버튼 안에 짧은 글자 (표식 크기 줄이기·키우기)
class BsStepButton extends StatelessWidget {
  const BsStepButton({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.onPressed,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: semanticLabel,
      onPressed: onPressed,
      child: BsSurface(
        radius: BsRadius.sm,
        style: BsSurfaceStyle.outlined,
        child: SizedBox(
          width: BsSizes.stepButtonWidth,
          height: BsSizes.stepButtonHeight,
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              style: BsTypography.label.copyWith(
                fontFeatures: BsTypography.timecode.fontFeatures,
                color: BsColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
