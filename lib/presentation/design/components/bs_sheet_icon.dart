import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_spacing.dart';

/// 시트 머리의 큰 선 아이콘 하나 (장식용, 읽기 도구는 건너뜀)
class BsSheetIcon extends StatelessWidget {
  const BsSheetIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    // 시트 손잡이에 붙지 않게 위를 띄움
    child: Padding(
      padding: const EdgeInsets.only(top: BsSpacing.lg),
      child: Icon(icon, size: BsSizes.sheetIcon, color: BsColors.textPrimary),
    ),
  );
}
