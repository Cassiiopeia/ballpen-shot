import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';

/// 프리셋 미리보기 그림: 주어진 크기를 채우는 고정 포물선
class TrajectoryPresetThumbnail extends StatelessWidget {
  const TrajectoryPresetThumbnail({super.key, required this.style});

  final TrajectoryStyle style;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox.expand(
        child: CustomPaint(painter: TrajectoryPainter.preview(style: style)),
      ),
    );
  }
}
