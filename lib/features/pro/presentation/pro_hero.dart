import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';

/// PRO 로 고를 수 있는 선 미리보기: 코스 장면 + 모양이 다른 선 2개
class ProHero extends StatelessWidget {
  const ProHero({super.key});

  // 둘째 타구: 같은 출발점에서 더 낮게 (선 영역 높이 배율, 출발점 위치 비율)
  static const double _secondShotHeightScale = 0.62;
  static const FractionalOffset _teeOffset = FractionalOffset(0, 0.9);

  static TrajectoryStyle _presetStyle(String presetId) => trajectoryPresets
      .firstWhere((TrajectoryPreset preset) => preset.id == presetId)
      .style;

  @override
  Widget build(BuildContext context) {
    final TrajectoryStyle first = _presetStyle('comet');
    final TrajectoryStyle second = _presetStyle('neon');
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BsRadius.inner),
        child: AspectRatio(
          aspectRatio: TrajectoryCourse.aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              TrajectoryCourse(style: first),
              // 코스 그림의 선 영역과 같은 자리
              FractionallySizedBox(
                alignment: const Alignment(TrajectoryCourse.lineAlignmentX, 0),
                widthFactor: TrajectoryCourse.lineWidthFactor,
                child: Transform.scale(
                  scaleY: _secondShotHeightScale,
                  alignment: _teeOffset,
                  child: CustomPaint(
                    painter: TrajectoryPainter.preview(
                      style: second,
                      isVideoScale: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
