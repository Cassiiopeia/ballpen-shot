import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 홈 그림: 고정 궤적이 그려졌다 사라지기를 반복
class HomeTrajectoryHero extends StatefulWidget {
  const HomeTrajectoryHero({super.key});

  @override
  State<HomeTrajectoryHero> createState() => _HomeTrajectoryHeroState();
}

class _HomeTrajectoryHeroState extends State<HomeTrajectoryHero>
    with SingleTickerProviderStateMixin {
  static const double _aspectRatio = 1.25;

  // 한 바퀴: 그리기(마지막 점 시각까지) + 사라진 뒤 쉬는 시간
  static const Duration _loopDuration = Duration(milliseconds: 3200);
  static const String _heroPresetId = 'neon';

  // 낮게 출발 > 꼭대기 > 내려오는 샷 (정규화 좌표)
  static const List<TrajectoryPoint> _heroPoints = <TrajectoryPoint>[
    TrajectoryPoint(time: Duration.zero, position: Offset(0.1, 0.84)),
    TrajectoryPoint(
      time: Duration(milliseconds: 600),
      position: Offset(0.4, 0.34),
    ),
    TrajectoryPoint(
      time: Duration(milliseconds: 1150),
      position: Offset(0.68, 0.24),
    ),
    TrajectoryPoint(
      time: Duration(milliseconds: 1800),
      position: Offset(0.9, 0.52),
    ),
  ];

  static final TrajectoryCurve _heroCurve = TrajectoryCurve.fromPoints(
    _heroPoints,
  );
  static final TrajectoryStyle _heroStyle = trajectoryPresets
      .firstWhere((TrajectoryPreset preset) => preset.id == _heroPresetId)
      .style
      .copyWith(isFadeOutEnabled: true, hasBallMarker: true);

  late final AnimationController _loopController = AnimationController(
    vsync: this,
    duration: _loopDuration,
  )..repeat();

  @override
  void dispose() {
    _loopController.dispose();
    super.dispose();
  }

  Duration _readLoopPosition() => _loopDuration * _loopController.value;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: _aspectRatio,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: BsColors.surface,
          borderRadius: BorderRadius.circular(BsRadius.xl),
          border: Border.all(
            color: BsColors.glassBorder,
            width: BsSizes.borderWidth,
          ),
        ),
        child: RepaintBoundary(
          child: CustomPaint(
            painter: TrajectoryPainter(
              curve: _heroCurve,
              style: _heroStyle,
              readPosition: _readLoopPosition,
              isFullPathVisible: false,
              repaint: _loopController,
            ),
          ),
        ),
      ),
    );
  }
}
