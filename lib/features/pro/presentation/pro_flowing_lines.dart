import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/pro/presentation/pro_shot_lines.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 설정 PRO 카드 바탕: 선이 천천히 흔들리고 빛 점이 선을 따라 흐름 (동작 줄이기: 정지)
class ProFlowingLines extends StatefulWidget {
  const ProFlowingLines({super.key});

  @override
  State<ProFlowingLines> createState() => _ProFlowingLinesState();
}

class _ProFlowingLinesState extends State<ProFlowingLines>
    with SingleTickerProviderStateMixin {
  static const Duration _flowPeriod = Duration(seconds: 6);
  // 선마다 (프리셋, 출발 x, 도착 x, 정점 높이) 상자 비율
  static const List<(String, double, double, double)> _layout =
      <(String, double, double, double)>[
        ('neon', 0.34, 0.99, 0.18),
        ('sunset', 0.44, 1.10, 0.48),
        ('meteor', 0.30, 1.04, 0.36),
        ('gold_line', 0.50, 1.20, 0.08),
        ('aurora', 0.40, 1.16, 0.62),
      ];

  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: _flowPeriod,
  );
  ui.Image? _linesImage;
  Size? _bakedSize;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _flow.stop();
    } else if (!_flow.isAnimating) {
      _flow.repeat();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    _linesImage?.dispose();
    super.dispose();
  }

  List<ProLine> _lines(Size box) => <ProLine>[
    for (final (String id, double start, double end, double apex) in _layout)
      (
        curve: proArcCurve(
          box,
          start: Offset(box.width * start, box.height * 1.15),
          end: Offset(box.width * end, box.height * 0.82),
          apexY: box.height * apex,
        ),
        // 날아가는 머리 표식 없이 선만
        style: proSceneStyle(
          id,
        ).copyWith(headEffect: TrajectoryHeadEffect.none, hasApexMarker: false),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Size box = constraints.biggest;
          final List<ProLine> lines = _lines(box);
          if (_bakedSize != box) {
            _linesImage?.dispose();
            _linesImage = bakeProLines(box, pixelRatio, lines);
            _bakedSize = box;
          }
          return RepaintBoundary(
            child: CustomPaint(
              size: box,
              painter: _FlowPainter(
                image: _linesImage!,
                lines: lines,
                flow: _flow,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FlowPainter extends CustomPainter {
  _FlowPainter({required this.image, required this.lines, required this.flow})
    : super(repaint: flow);

  final ui.Image image;
  final List<ProLine> lines;
  final Animation<double> flow;

  // 위아래 흔들림 폭(논리 픽셀), 빛 점 반지름
  static const double _swayPixels = 3;
  static const double _lightRadius = 2.5;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(0, math.sin(flow.value * 2 * math.pi) * _swayPixels);
    drawBakedProLines(canvas, size, image);
    final Paint light = Paint()..color = BsColors.accent;
    for (final (int index, ProLine line) in lines.indexed) {
      final double position = (flow.value + index * 0.23) % 1;
      final Offset sample = line
          .curve
          .samples[(position * (line.curve.samples.length - 1)).round()];
      canvas.drawCircle(
        Offset(sample.dx * size.width, sample.dy * size.height),
        _lightRadius,
        light,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlowPainter oldDelegate) => oldDelegate.image != image;
}
