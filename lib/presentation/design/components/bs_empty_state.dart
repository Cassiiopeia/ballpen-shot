import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_rise_in.dart';
import 'bs_word_text.dart';

/// 빈 상태: 옅은 선 아이콘 + 짧은 한 줄, 가운데보다 조금 위, 아래에서 올라오며 등장
class BsEmptyState extends StatelessWidget {
  const BsEmptyState({super.key, required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return BsRiseIn(
      child: Padding(
        // 큰 글자에서도 문구가 화면 끝에 닿지 않음
        // 아래 여백만큼 묶음이 가운데보다 위로
        padding: const EdgeInsets.fromLTRB(
          BsSpacing.screenEdge,
          0,
          BsSpacing.screenEdge,
          BsSizes.emptyStateLift,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(
                icon,
                size: BsSizes.sheetIcon,
                color: BsColors.textDisabled,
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
