import 'package:flutter/widgets.dart';

import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_rise_in.dart';
import 'bs_word_text.dart';

/// 빈 상태: 그림 없이 짧은 한 줄을 가운데, 아래에서 올라오며 등장
class BsEmptyState extends StatelessWidget {
  const BsEmptyState({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return BsRiseIn(
      child: Padding(
        // 큰 글자에서도 문구가 화면 끝에 닿지 않음
        padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
        child: BsWordText(
          title,
          textAlign: TextAlign.center,
          style: BsTypography.sectionTitle,
        ),
      ),
    );
  }
}
