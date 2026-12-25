import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import '../tokens/bs_colors.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_label_fit.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';

/// 목록·옵션 시트 머리 줄: 왼쪽 크고 굵은 제목 + 오른쪽 짧은 요약값이나 버튼
/// 둘이 한 줄에 못 들어가면 요약값을 제목 아래로
class BsSheetTitle extends StatelessWidget {
  const BsSheetTitle(this.title, {super.key, this.summary, this.trailing});

  final String title;
  // 오른쪽 요약값 (\n 으로 줄 구분)
  final String? summary;
  // 오른쪽 버튼 등 (summary 와 함께 쓰지 않음)
  final Widget? trailing;

  // 이 배율까지 넘치는 제목은 줄여서 한 줄 유지
  static const double _maximumShrinkRatio = 1.2;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: BsSizes.touchTarget),
      // 큰 글자에서도 위 내용과 붙지 않음 (기본 글자에서는 최소 높이 안)
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: BsSpacing.sm),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) =>
              _buildContent(context, constraints.maxWidth),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, double maximumWidth) {
    final String? summary = this.summary;
    final TextStyle summaryStyle = BsTypography.label.copyWith(
      color: BsColors.textSecondary,
    );
    final double titleWidth = BsLabelFit.measureWidth(
      context,
      title,
      BsTypography.headline,
    );
    final double besideWidth = summary == null
        ? 0
        : BsLabelFit.measureWidth(context, summary, summaryStyle) +
              BsSpacing.md;
    final bool isStacked =
        summary != null && titleWidth + besideWidth > maximumWidth;
    final Widget heading = Semantics(
      header: true,
      child: _buildTitle(
        canShrink:
            trailing == null &&
            titleWidth <=
                (maximumWidth - (isStacked ? 0 : besideWidth)) *
                    _maximumShrinkRatio,
      ),
    );
    if (summary == null) {
      final Widget? trailing = this.trailing;
      return Row(
        children: <Widget>[
          Expanded(child: heading),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: BsSpacing.md),
            trailing,
          ],
        ],
      );
    }
    if (isStacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          heading,
          const SizedBox(height: BsSpacing.xs),
          Text(summary.replaceAll('\n', ' · '), style: summaryStyle),
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: heading),
        const SizedBox(width: BsSpacing.md),
        Text(summary, textAlign: TextAlign.end, style: summaryStyle),
      ],
    );
  }

  Widget _buildTitle({required bool canShrink}) {
    // 줄여 한 줄에 못 넣는 제목은 여러 줄, 낱말 중간에서는 끊지 않음
    if (!canShrink) return BsWordText(title, style: BsTypography.headline);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        KoreanLineBreak.keepWordsWhole(title),
        semanticsLabel: title,
        style: BsTypography.headline,
      ),
    );
  }
}
