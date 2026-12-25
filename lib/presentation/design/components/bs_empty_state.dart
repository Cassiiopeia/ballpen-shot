import 'package:flutter/widgets.dart';

import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_illustration.dart';
import 'bs_rise_in.dart';
import 'bs_word_text.dart';

/// 빈 상태: 마스코트 그림 + 짧은 한 줄, 아래에서 올라오며 등장
class BsEmptyState extends StatelessWidget {
  const BsEmptyState({
    super.key,
    required this.illustration,
    required this.title,
  });

  final BsIllustrationKind illustration;
  final String title;

  @override
  Widget build(BuildContext context) {
    return BsRiseIn(
      child: Padding(
        // 큰 글자에서도 문구가 화면 끝에 닿지 않음
        padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // 낮은 화면에서는 그림이 줄어듦
            Flexible(
              child: BsIllustration(
                kind: illustration,
                size: BsSizes.emptyIllustration,
              ),
            ),
            const SizedBox(height: BsSpacing.md),
            BsWordText(
              title,
              textAlign: TextAlign.center,
              style: BsTypography.sectionTitle,
            ),
          ],
        ),
      ),
    );
  }
}
