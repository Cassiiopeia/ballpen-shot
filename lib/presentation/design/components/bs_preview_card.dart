import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_lock_mark.dart';
import 'bs_pressable.dart';

/// 큰 미리보기 카드: 그림 위에 이름, 선택 시 흰 고리 (프리셋 고르기용)
class BsPreviewCard extends StatelessWidget {
  const BsPreviewCard({
    super.key,
    required this.label,
    required this.preview,
    required this.isSelected,
    required this.onPressed,
    this.cardColor = BsColors.raised,
    this.isLocked = false,
    this.freeLabel,
    this.width = BsSizes.presetCardWidth,
    this.positionLabel,
  });

  final String label;
  // 줄에 맞춘 칸 폭
  final double width;
  // 화면 읽기용 자리 (19개 중 3번째)
  final String? positionLabel;
  final Widget preview;
  final bool isSelected;
  final VoidCallback onPressed;
  // 그림 바탕과 이름 자리가 한 면이 되게 맞춤
  final Color cardColor;
  // 이름 옆 PRO 표식: 선 그림을 가리지 않음 (누르면 미리 보기 뒤 구매 안내)
  final bool isLocked;
  // 잠긴 카드 줄에서 무료 카드의 이름 옆 한마디 (null: 없음)
  final String? freeLabel;

  // 아래 이름이 그림과 겹치지 않게 비워 두는 높이
  static const double _labelBandHeight = BsSpacing.xl - BsSpacing.xs;

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: <String>[
        label,
        ?freeLabel,
        ?positionLabel,
        if (isLocked) AppLocalizations.of(context).commonLocked,
      ].join(', '),
      isSelected: isSelected,
      onPressed: onPressed,
      child: AnimatedContainer(
        duration: BsMotion.resolve(context, BsMotion.normal),
        curve: BsMotion.curve,
        width: width,
        height: BsSizes.presetCardHeight,
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(BsRadius.inner),
          border: Border.all(
            color: isSelected ? BsColors.selectionRing : BsColors.transparent,
            width: BsSizes.selectionMarkStrokeWidth,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(BsRadius.inner),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned.fill(bottom: _labelBandHeight, child: preview),
              // 큰 글자에서도 이름이 아래 띠를 넘지 않게 줄여 넣음
              Positioned(
                left: BsSpacing.sm,
                right: BsSpacing.xs,
                bottom: BsSpacing.sm - BsSpacing.xxs,
                height: _labelBandHeight - BsSpacing.xs,
                child: _buildName(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 이름 + 무료 한마디나 고른 잠긴 카드의 표식 (칸이 좁으면 함께 줄임)
  Widget _buildName() {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            style: BsTypography.caption.copyWith(
              color: isSelected ? BsColors.textPrimary : BsColors.textSecondary,
            ),
          ),
          if (freeLabel case final String freeText) ...<Widget>[
            const SizedBox(width: BsSpacing.xs),
            ExcludeSemantics(
              child: Text(
                freeText,
                maxLines: 1,
                style: BsTypography.caption.copyWith(color: BsColors.textMeta),
              ),
            ),
          ],
          if (isLocked && isSelected) ...<Widget>[
            const SizedBox(width: BsSpacing.xs),
            const ExcludeSemantics(child: BsLockMark()),
          ],
        ],
      ),
    );
  }
}
