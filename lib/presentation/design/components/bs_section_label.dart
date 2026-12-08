import 'package:flutter/widgets.dart';

import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';

/// 판 밖 구역 이름: 판 안 글 시작선에 맞춤, 앞 판과 32, 아래 판과 12
class BsSectionLabel extends StatelessWidget {
  const BsSectionLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          BsSpacing.cardInset,
          BsSpacing.xxl,
          BsSpacing.cardInset,
          BsSpacing.md,
        ),
        child: Text(label, style: BsTypography.sectionLabel),
      ),
    );
  }
}
