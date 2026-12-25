import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/pro/presentation/pro_shot_lines.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_course_backdrop.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 구매 직후 장면: 모든 프리셋 선이 한꺼번에 날아감 (한 번, 동작 줄이기: 다 그린 그림)
class ProBurstScene extends StatefulWidget {
  const ProBurstScene({super.key});

  @override
  State<ProBurstScene> createState() => _ProBurstSceneState();
}

class _ProBurstSceneState extends State<ProBurstScene>
    with SingleTickerProviderStateMixin {
  static const Duration _burstDuration = Duration(milliseconds: 1600);
  // 골퍼 스윙이 차지하는 구간, 선마다 늦게 출발하는 간격, 한 선이 나는 구간 (전체 시간 비율)
  static const double _swingPortion = 0.6;
  static const double _stagger = 0.022;
  static const double _flightLength = 0.55;

  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: _burstDuration,
  )..addStatusListener(_onStatus);
  ui.Image? _finishedImage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _burst.value = 1;
    } else if (!_burst.isAnimating && !_burst.isCompleted) {
      _burst.forward();
    }
  }

  @override
  void dispose() {
    _burst.dispose();
    _finishedImage?.dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status.isCompleted && mounted) setState(() {});
  }

  /// 착지·정점을 고르게 흩뿌린 19선
  List<ProLine> _lines(Size box) {
    final int count = trajectoryPresets.length;
    return <ProLine>[
      for (final (int index, TrajectoryPreset preset)
          in trajectoryPresets.indexed)
        (
          curve: proCourseShot(
            box,
            landingX: 0.56 + (index * 7 % count) / count * 0.43,
            landingY: 0.66 + (index % 4) * 0.04,
            apexHeight: 0.06 + (index * 11 % count) / count * 0.5,
          ),
          style: proSceneStyle(preset.id),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Size box = constraints.biggest;
          final List<ProLine> lines = _lines(box);
          if (_burst.isCompleted) {
            _finishedImage?.dispose();
            _finishedImage = bakeProLines(box, pixelRatio, lines);
          }
          return BsCourseBackdrop(
            swing: _burst.drive(
              CurveTween(curve: const Interval(0, _swingPortion)),
            ),
            child: RepaintBoundary(
              child: CustomPaint(
                size: box,
                painter: _BurstPainter(
                  lines: lines,
                  finished: _burst.isCompleted ? _finishedImage : null,
                  burst: _burst,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter({
    required this.lines,
    required this.finished,
    required this.burst,
  }) : super(repaint: burst);

  final List<ProLine> lines;
  final ui.Image? finished;
  final Animation<double> burst;

  @override
  void paint(Canvas canvas, Size size) {
    final ui.Image? image = finished;
    if (image != null) {
      drawBakedProLines(canvas, size, image);
      return;
    }
    for (final (int index, ProLine line) in lines.indexed) {
      final double progress = Curves.easeOutCubic.transform(
        ((burst.value -
                    _ProBurstSceneState._swingPortion *
                        BsCourseBackdrop.impactValue -
                    index * _ProBurstSceneState._stagger) /
                _ProBurstSceneState._flightLength)
            .clamp(0.0, 1.0),
      );
      if (progress <= 0) continue;
      // 날아가는 동안은 번짐 없이 (19선을 매 프레임 그림)
      proLinePainter((
        curve: line.curve,
        style: line.style.copyWith(glowLevel: TrajectoryEffectLevel.off),
      ), progress: progress).paint(canvas, size);
    }
  }

  @override
  bool shouldRepaint(_BurstPainter oldDelegate) =>
      oldDelegate.finished != finished;
}
