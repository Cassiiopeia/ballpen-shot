import 'package:flutter/material.dart' show SelectableText;
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 긴 글 상자: 패널 안 작은 글자, 길게 눌러 선택 가능 (로그·판단값 보기)
class DevTextBlock extends StatelessWidget {
  const DevTextBlock({super.key, required this.text, this.emptyText = '없음'});

  final String? text;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final String? text = this.text;
    final bool isEmpty = text == null || text.isEmpty;
    return BsPanel(
      radius: BsRadius.inner,
      padding: const EdgeInsets.all(BsSpacing.md),
      child: SelectableText(
        isEmpty ? emptyText : text,
        style: BsTypography.caption.copyWith(
          color: isEmpty ? BsColors.textSecondary : BsColors.textPrimary,
        ),
      ),
    );
  }
}
