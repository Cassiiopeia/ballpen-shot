import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_spacing.dart';

/// 잠긴 항목 표시: 작은 자물쇠 (설명 글 없음, 음성 안내는 '잠김')
class BsLockMark extends StatelessWidget {
  const BsLockMark({super.key});

  static const String semanticLabel = '잠김';

  @override
  Widget build(BuildContext context) {
    return const Icon(
      Icons.lock_rounded,
      size: BsSizes.tileBadgeIcon,
      color: BsColors.textSecondary,
      semanticLabel: semanticLabel,
    );
  }
}
