import 'package:flutter/material.dart';

import '../../../core/format/korean_line_break.dart';
import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import '../tokens/bs_typography.dart';
import 'bs_panel.dart';
import 'bs_pressable.dart';
import 'bs_progress_spinner.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 상태 알약: 영상 위 검정 반투명 알약 한 줄. 진행 원·아이콘 > 라벨 > 값 > 닫기
/// onPressed가 있으면 라벨 영역이 버튼, onClosePressed가 있으면 닫기 버튼 표시
class BsStatusPill extends StatelessWidget {
  const BsStatusPill({
    super.key,
    required this.label,
    this.valueLabel,
    this.progress,
    this.icon,
    this.onPressed,
    this.onClosePressed,
    this.closeSemanticLabel,
  });

  final String label;
  final String? valueLabel;
  // 0..1, 있으면 앞에 진행 원 표시
  final double? progress;
  final IconData? icon;
  final VoidCallback? onPressed;
  final VoidCallback? onClosePressed;
  // null: 닫기
  final String? closeSemanticLabel;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onPressed = this.onPressed;
    final VoidCallback? onClosePressed = this.onClosePressed;
    final Widget content = _buildContent();
    return BsPanel(
      style: BsSurfaceStyle.videoOverlay,
      radius: BsRadius.pill,
      // 최소 높이만 고정: 큰 글자에서 줄바꿈하면 늘어남
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: BsSizes.touchTarget),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: onPressed == null
                  ? content
                  : BsPressable(
                      semanticLabel: label,
                      onPressed: onPressed,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: BsSizes.touchTarget,
                        ),
                        child: Center(
                          widthFactor: 1,
                          heightFactor: 1,
                          child: content,
                        ),
                      ),
                    ),
            ),
            if (onClosePressed != null)
              _buildCloseButton(context, onClosePressed),
          ],
        ),
      ),
    );
  }

  /// 진행 원·아이콘 > 라벨 > 값 (닫기 버튼이 있으면 오른쪽 여백을 줄임)
  Widget _buildContent() {
    final double? progress = this.progress;
    final IconData? icon = this.icon;
    final String? valueLabel = this.valueLabel;
    return Padding(
      padding: EdgeInsets.only(
        left: BsSpacing.lg,
        right: onClosePressed == null ? BsSpacing.lg : BsSpacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (progress != null) ...<Widget>[
            BsProgressSpinner(progress: progress),
            const SizedBox(width: BsSpacing.sm),
          ],
          if (icon != null) ...<Widget>[
            Icon(icon, size: BsSizes.iconSmall, color: BsColors.accent),
            const SizedBox(width: BsSpacing.sm),
          ],
          Flexible(
            child: Text(
              KoreanLineBreak.keepWordsWhole(label),
              semanticsLabel: label,
              style: BsTypography.label,
            ),
          ),
          if (valueLabel != null) ...<Widget>[
            const SizedBox(width: BsSpacing.sm),
            Flexible(
              child: Text(
                valueLabel,
                style: BsTypography.label.copyWith(
                  color: BsColors.textSecondary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCloseButton(BuildContext context, VoidCallback onClosePressed) {
    return BsPressable(
      semanticLabel:
          closeSemanticLabel ?? AppLocalizations.of(context).commonClose,
      onPressed: onClosePressed,
      child: const SizedBox.square(
        dimension: BsSizes.touchTarget,
        child: Icon(
          Icons.close_rounded,
          size: BsSizes.iconSmall,
          color: BsColors.textSecondary,
        ),
      ),
    );
  }
}
