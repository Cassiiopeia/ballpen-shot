import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_frame.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 저장 완료 빛: 그려진 선을 따라 흰 빛이 한 번 지나감 (타구가 여럿이면 차례로)
/// 동작 줄이기면 빛 없음
class ExportStageLight extends StatefulWidget {
  const ExportStageLight({
    super.key,
    required this.flights,
    required this.style,
    required this.sceneTime,
  });

  // 비어 있지 않은 타구 목록
  final List<BallFlight> flights;
  final TrajectoryStyle style;
  // 선 좌표를 맞춘 장면의 시각 (장면 위의 선과 같은 값)
  final Duration sceneTime;

  @override
  State<ExportStageLight> createState() => _ExportStageLightState();
}

class _ExportStageLightState extends State<ExportStageLight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BsMotion.exportLightPerLine * widget.flights.length,
  );
  late final List<List<Offset>> _paths = <List<Offset>>[
    for (final BallFlight flight in widget.flights) _samplesOf(flight),
  ];
  bool _hasStarted = false;

  /// 선이 다 그려진 화면 좌표 표본 (0..1)
  List<Offset> _samplesOf(BallFlight flight) =>
      TrajectoryFrameResolver.resolve(
        TrajectoryFrameResolver.lineOf(flight),
        widget.style,
        PlayingMoment(
          drawTime: flight.points.last.time,
          isFullPathVisible: true,
          sceneTime: widget.sceneTime,
        ),
        TrajectoryFrameSampleCache(),
      )?.samples ??
      const <Offset>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted || BsMotion.isReduced(context)) return;
    _hasStarted = true;
    // 선이 끝까지 그려진 뒤에 출발
    Future<void>.delayed(BsMotion.fill, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BsMotion.isReduced(context)
      ? const SizedBox.shrink()
      : CustomPaint(painter: _LightPainter(_paths, _controller));
}

class _LightPainter extends CustomPainter {
  _LightPainter(this.paths, this.animation) : super(repaint: animation);

  final List<List<Offset>> paths;
  final Animation<double> animation;

  // 꼬리 길이(선 길이 비율)와 꼬리를 나누는 조각 수
  static const double _tailFraction = 0.22;
  static const int _tailSegmentCount = 18;

  @override
  void paint(Canvas canvas, Size size) {
    final double value = animation.value;
    if (value <= 0 || value >= 1) return;
    final double position = value * paths.length;
    final int index = position.floor().clamp(0, paths.length - 1);
    final ui.Path line = _toPath(paths[index], size);
    final List<ui.PathMetric> metrics = line.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final ui.PathMetric metric = metrics.first;
    // 앞뒤가 고른 곡선: 앱 기본 곡선은 앞이 빨라 빛이 끝에만 머묾
    final double progress = Curves.easeInOutSine.transform(position - index);
    // 머리가 끝을 지난 뒤 꼬리까지 빠져나감
    final double head = progress * (1 + _tailFraction);
    for (int segment = 0; segment < _tailSegmentCount; segment++) {
      final double strength = (segment + 1) / _tailSegmentCount;
      final double from =
          head - _tailFraction * (1 - segment / _tailSegmentCount);
      final double to = from + _tailFraction / _tailSegmentCount;
      if (to <= 0 || from >= 1) continue;
      canvas.drawPath(
        metric.extractPath(
          from.clamp(0, 1) * metric.length,
          to.clamp(0, 1) * metric.length,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = BsSizes.exportLightWidth * strength
          ..color = BsColors.lightSweep.withValues(alpha: strength)
          ..maskFilter = const MaskFilter.blur(
            BlurStyle.normal,
            BsSizes.exportLightBlur,
          ),
      );
    }
    if (head >= 1) return;
    final Offset? tip = metric
        .getTangentForOffset(head * metric.length)
        ?.position;
    if (tip == null) return;
    canvas
      ..drawCircle(
        tip,
        BsSizes.exportLightWidth * 1.6,
        Paint()
          ..color = BsColors.lightSweep.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(
            BlurStyle.normal,
            BsSizes.exportLightBlur * 3,
          ),
      )
      ..drawCircle(
        tip,
        BsSizes.exportLightWidth * 0.55,
        Paint()..color = BsColors.accent,
      );
  }

  ui.Path _toPath(List<Offset> samples, Size size) {
    final ui.Path path = ui.Path();
    for (int index = 0; index < samples.length; index++) {
      final double x = samples[index].dx * size.width;
      final double y = samples[index].dy * size.height;
      index == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path;
  }

  @override
  bool shouldRepaint(_LightPainter oldDelegate) => oldDelegate.paths != paths;
}
