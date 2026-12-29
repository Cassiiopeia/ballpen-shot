import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 실제 골프장 장면 위의 선 (설정의 기본 선 미리보기)
class TrajectoryCourse extends StatelessWidget {
  const TrajectoryCourse({super.key, required this.style});
  final TrajectoryStyle style;

  // 첫 실행 마지막 장면(세로)에서 남길 곳: 하늘, 지평선, 페어웨이 윗부분
  static const Alignment _sceneAlignment = Alignment(0, -0.32);
  // 선 출발점(미리보기 곡선 y .82)이 페어웨이에 놓이는 영역
  static const double aspectRatio = 16 / 9;
  static const double lineWidthFactor = 0.79;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const BsIllustration.fill(
            kind: BsIllustrationKind.introDriveLast,
            alignment: _sceneAlignment,
          ),
          FractionallySizedBox(
            widthFactor: lineWidthFactor,
            child: AnimatedSwitcher(
              duration: BsMotion.resolve(context, BsMotion.normal),
              switchInCurve: BsMotion.curve,
              child: SizedBox.expand(
                key: ValueKey<TrajectoryStyle>(style),
                child: CustomPaint(
                  painter: TrajectoryPainter.preview(
                    style: style,
                    isVideoScale: true,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 대기 중에는 분석 수치와 무관한 짧은 장식 동작만 표시: 장면 없이 선 하나가 그려짐
class TrajectoryLoading extends StatefulWidget {
  const TrajectoryLoading({super.key, this.isCompact = false});
  final bool isCompact;
  @override
  State<TrajectoryLoading> createState() => _TrajectoryLoadingState();
}

class _TrajectoryLoadingState extends State<TrajectoryLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: BsMotion.skeletonPulse,
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double> flight = _pulse.drive(
      CurveTween(curve: BsMotion.curve),
    );
    if (widget.isCompact) return TrajectoryActivityMark(progress: flight);
    return Center(
      child: SizedBox(
        height: BsSizes.analysisSceneHeight,
        child: AspectRatio(
          aspectRatio: TrajectoryCourse.aspectRatio,
          // 바탕은 화면의 어두운 색 그대로, 선만 가운데
          child: Center(
            child: FractionallySizedBox(
              widthFactor: TrajectoryCourse.lineWidthFactor,
              child: RepaintBoundary(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: TrajectoryPainter.preview(
                    style: trajectoryPresets.first.style,
                    isVideoScale: true,
                    progress: flight,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 좁은 조작 줄에서는 코스를 빼고 같은 선만 표시
class TrajectoryActivityMark extends StatelessWidget {
  const TrajectoryActivityMark({super.key, required this.progress});
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: BsSizes.chipHeight,
    height: BsSizes.iconSmall,
    child: RepaintBoundary(
      child: CustomPaint(
        painter: TrajectoryPainter.preview(
          style: trajectoryPresets.first.style,
          progress: progress,
        ),
      ),
    ),
  );
}

/// 편집 중 표시되는 작은 선은 현재 분석량에 도달하면 멈춤
class AnalysisTrajectoryMark extends StatelessWidget {
  const AnalysisTrajectoryMark({super.key, required this.fraction});
  final double fraction;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(end: fraction.clamp(0.0, 1.0)),
    duration: BsMotion.resolve(context, BsMotion.fill),
    curve: BsMotion.curve,
    builder: (context, value, child) =>
        TrajectoryActivityMark(progress: AlwaysStoppedAnimation<double>(value)),
  );
}
