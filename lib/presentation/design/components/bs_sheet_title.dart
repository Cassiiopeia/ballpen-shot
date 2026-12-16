import 'package:flutter/widgets.dart';

import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';

/// 목록·옵션 시트 머리 줄: 왼쪽 크고 굵은 제목 + 오른쪽 짧은 요약값이나 버튼
class BsSheetTitle extends StatelessWidget {
  const BsSheetTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final Widget? trailing = this.trailing;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: BsSizes.touchTarget),
      // 큰 글자에서도 위 내용과 붙지 않음 (기본 글자에서는 최소 높이 안)
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: BsSpacing.sm),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: BsTypography.headline),
              ),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: BsSpacing.md),
              trailing,
            ],
          ],
        ),
      ),
    );
  }
}
