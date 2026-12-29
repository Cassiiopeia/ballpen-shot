import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_spacing.dart';

/// 진행 원: progress가 있으면 강조색 진행률 원(실패가 남으면 위험 색), 없으면 기본 색 무한 회전
/// 크기는 dimension, 생략하면 진행률 원 iconSmall / 무한 회전 icon
class BsProgressSpinner extends StatelessWidget {
  const BsProgressSpinner({
    super.key,
    this.progress,
    this.dimension,
    this.isDanger = false,
  });

  /// 0~1, null이면 무한 회전
  final double? progress;
  final double? dimension;
  // 실패가 남은 진행 고리
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final double? progress = this.progress;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension:
            dimension ?? (progress == null ? BsSizes.icon : BsSizes.iconSmall),
        child: progress == null
            ? const CircularProgressIndicator(
                strokeWidth: BsSizes.progressStrokeWidth,
              )
            : CircularProgressIndicator(
                value: progress,
                strokeWidth: BsSizes.progressStrokeWidth,
                color: isDanger ? BsColors.danger : BsColors.accent,
                backgroundColor: BsColors.trackInactive,
              ),
      ),
    );
  }
}
