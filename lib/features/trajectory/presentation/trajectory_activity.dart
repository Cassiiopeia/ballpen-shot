import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 실제 골프장 장면 위의 선 (설정의 기본 선 미리보기)
/// 멈춘 선, 자동 페이드만 바꾼 때는 출발부터 한 번 그려지고 (켰으면 사라졌다가) 다시 멈춤
class TrajectoryCourse extends StatefulWidget {
  const TrajectoryCourse({super.key, required this.style});
  final TrajectoryStyle style;

  // 첫 실행 마지막 장면(세로)에서 남길 곳: 하늘, 지평선, 페어웨이 윗부분
  static const Alignment _sceneAlignment = Alignment(0, -0.32);
  // 선 출발점(미리보기 곡선 y .82)이 페어웨이에 놓이는 영역
  static const double aspectRatio = 16 / 9;
  static const double lineWidthFactor = 0.79;

  @override
  State<TrajectoryCourse> createState() => _TrajectoryCourseState();
}

class _TrajectoryCourseState extends State<TrajectoryCourse>
    with SingleTickerProviderStateMixin {
  // 시간은 재생할 때마다 페이드 켬·끔에 맞춰 정함
  late final AnimationController _replay = AnimationController(vsync: this);
  // 재생 중인 진행값 (비행 시간 배수, 1보다 크면 착지 뒤), null: 멈춘 선
  Animation<double>? _progress;

  @override
  void initState() {
    super.initState();
    _replay.addStatusListener((AnimationStatus status) {
      if (status.isCompleted) setState(() => _progress = null);
    });
  }

  @override
  void didUpdateWidget(TrajectoryCourse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style == widget.style) return;
    // 색·모양·두께는 멈춘 선에서 바로 보이므로 재생하지 않음
    final bool isFadeOnlyChange =
        oldWidget.style.copyWith(
          isFadeOutEnabled: widget.style.isFadeOutEnabled,
        ) ==
        widget.style;
    if (isFadeOnlyChange && !BsMotion.isReduced(context)) {
      _playOnce();
    } else {
      _replay.stop();
      _progress = null;
    }
  }

  @override
  void dispose() {
    _replay.dispose();
    super.dispose();
  }

  /// 출발 > 착지 (페이드면 유지 > 지우기까지) 한 번
  void _playOnce() {
    final Duration flight = TrajectoryPainter.previewFlightDuration;
    final Duration total = widget.style.isFadeOutEnabled
        ? TrajectoryFadeOut.eraseEndTime(
            startTime: Duration.zero,
            endTime: flight,
          )
        : flight;
    _replay.duration = total;
    _progress = Tween<double>(
      begin: 0,
      end: total.inMicroseconds / flight.inMicroseconds,
    ).animate(_replay);
    _replay.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double>? progress = _progress;
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const BsIllustration.fill(
            kind: BsIllustrationKind.introDriveLast,
            alignment: TrajectoryCourse._sceneAlignment,
          ),
          FractionallySizedBox(
            widthFactor: TrajectoryCourse.lineWidthFactor,
            child: progress == null
                ? AnimatedSwitcher(
                    duration: BsMotion.resolve(context, BsMotion.normal),
                    switchInCurve: BsMotion.curve,
                    child: _buildLine(
                      key: ValueKey<TrajectoryStyle>(widget.style),
                    ),
                  )
                : _buildLine(progress: progress),
          ),
        ],
      ),
    );
  }

  Widget _buildLine({Key? key, Animation<double>? progress}) {
    return SizedBox.expand(
      key: key,
      child: CustomPaint(
        painter: TrajectoryPainter.preview(
          style: widget.style,
          isVideoScale: true,
          progress: progress,
        ),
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
