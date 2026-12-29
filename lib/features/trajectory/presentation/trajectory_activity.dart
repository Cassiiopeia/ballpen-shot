import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 설정과 같은 코스 위의 선. 진행값이 없으면 설정 미리보기 그대로 표시
class TrajectoryCourse extends StatelessWidget {
  const TrajectoryCourse({
    super.key,
    required this.style,
    this.progress,
    this.background,
    this.lineHeightFactor = 1,
  });
  final TrajectoryStyle style;
  final Animation<double>? progress;
  // 코스 그림 대신 쓸 장면 (null: 기본 코스 그림)
  final Widget? background;
  // 선 영역 높이 배수 (1보다 크면 출발점은 그대로, 꼭대기만 장면 위 하늘로)
  final double lineHeightFactor;

  // 선 출발점(미리보기 곡선 y .82)이 높이 배수와 무관하게 제자리인 세로 정렬
  static const double _lineAlignmentY = 0.64;

  // 코스 그림의 골퍼 앞과 깃발을 잇는 영역
  static const double aspectRatio = 16 / 9;
  static const double lineWidthFactor = 0.79;
  static const double lineAlignmentX = 0.75;

  @override
  Widget build(BuildContext context) {
    final Animation<double>? flight = progress;
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: <Widget>[
          background ??
              const BsIllustration.fill(
                kind: BsIllustrationKind.trajectoryPreviewScene,
              ),
          FractionallySizedBox(
            alignment: const Alignment(lineAlignmentX, _lineAlignmentY),
            widthFactor: lineWidthFactor,
            heightFactor: lineHeightFactor,
            child: flight == null
                ? AnimatedSwitcher(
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
                  )
                : RepaintBoundary(
                    child: CustomPaint(
                      painter: TrajectoryPainter.preview(
                        style: style,
                        isVideoScale: true,
                        progress: flight,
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
