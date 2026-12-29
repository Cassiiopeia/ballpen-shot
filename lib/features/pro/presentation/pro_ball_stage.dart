import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/pro/presentation/pro_shot_lines.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// PRO 장면: 검은 유광 바닥의 공에서 선이 차례로 솟고 멈춤 (동작 줄이기: 다 솟은 정지 그림)
/// 구매 전은 오른쪽으로 여섯 선, 산 뒤는 모든 선이 좌우 부채로
class ProBallStage extends StatefulWidget {
  const ProBallStage({super.key, this.isFanned = false});

  final bool isFanned;

  @override
  State<ProBallStage> createState() => _ProBallStageState();
}

class _ProBallStageState extends State<ProBallStage>
    with SingleTickerProviderStateMixin {
  late final _StageTiming _timing = widget.isFanned
      ? _StageTiming.fanned
      : _StageTiming.offer;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _timing.total(_presetIds.length),
  );
  late final List<String> _presetIds = widget.isFanned
      ? <String>[
          for (final TrajectoryPreset preset in trajectoryPresets) preset.id,
        ]
      : const <String>[
          'tour',
          'neon',
          'sunset',
          'aurora',
          'comet',
          'gold_line',
        ];
  final _BakedLines _baked = _BakedLines();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && !_controller.isCompleted) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _baked.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final _StageGeometry geometry = _StageGeometry(
            constraints.biggest,
            isFanned: widget.isFanned,
          );
          final List<ProLine> lines = <ProLine>[
            for (final (int index, String presetId) in _presetIds.indexed)
              geometry.lineAt(index, presetId),
          ];
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.hardEdge,
            children: <Widget>[
              RepaintBoundary(
                child: CustomPaint(
                  painter: _LinesPainter(
                    lines: lines,
                    baked: _baked,
                    timing: _timing,
                    animation: _controller,
                    pixelRatio: pixelRatio,
                  ),
                ),
              ),
              _buildReflection(geometry.ballRect),
              Positioned.fromRect(
                rect: geometry.ballRect,
                child: const BsIllustration.fill(
                  kind: BsIllustrationKind.proBall,
                ),
              ),
              CustomPaint(
                painter: _LineGlowPainter(
                  lines: lines,
                  geometry: geometry,
                  timing: _timing,
                  animation: _controller,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 유광 바닥에 비친 공: 뒤집은 그림이 아래로 갈수록 사라짐
  Widget _buildReflection(Rect ballRect) {
    return Positioned.fromRect(
      rect: ballRect.translate(0, ballRect.height),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (Rect bounds) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: <Color>[BsColors.stageReflection, BsColors.transparent],
        ).createShader(bounds),
        child: Transform.flip(
          flipY: true,
          child: const BsIllustration.fill(kind: BsIllustrationKind.proBall),
        ),
      ),
    );
  }
}

/// 선이 솟는 시간표 (초): 첫 선 시작, 선 사이 간격, 한 선이 나는 시간
class _StageTiming {
  const _StageTiming({
    required this.firstSeconds,
    required this.staggerSeconds,
    required this.flightSeconds,
  });

  static const _StageTiming offer = _StageTiming(
    firstSeconds: 0.15,
    staggerSeconds: 0.28,
    flightSeconds: 1,
  );
  static const _StageTiming fanned = _StageTiming(
    firstSeconds: 0.2,
    staggerSeconds: 0.11,
    flightSeconds: 0.7,
  );

  final double firstSeconds;
  final double staggerSeconds;
  final double flightSeconds;

  Duration total(int lineCount) => Duration(
    milliseconds:
        ((firstSeconds + staggerSeconds * (lineCount - 1) + flightSeconds) *
                1000)
            .round(),
  );

  /// index 번째 선의 진행 0..1
  double progressOf(int index, double elapsedSeconds) =>
      Curves.easeOutCubic.transform(
        ((elapsedSeconds - firstSeconds - index * staggerSeconds) /
                flightSeconds)
            .clamp(0.0, 1.0),
      );
}

/// 상자 크기 > 공 자리와 선 곡선
class _StageGeometry {
  _StageGeometry(this.box, {required this.isFanned})
    : radius = math.min(
        math.min(
          box.width * (isFanned ? 0.21 : 0.19),
          box.height * (isFanned ? 0.16 : 0.18),
        ),
        isFanned ? 84 : 72,
      );

  final Size box;
  final bool isFanned;
  final double radius;

  // 공 아래로 반사가 보일 자리 (반지름 배수): 부채는 하늘을 넓게 쓰려고 좁힘
  static const double _offerFloorRoom = 1.55;
  static const double _fannedFloorRoom = 1.2;
  // 선 시작점의 깊이 (반지름 배수): 공 안에서 시작해 가장자리에서 솟아 보임
  static const double _launchDepth = 0.6;

  Offset get center => Offset(
    box.width * (isFanned ? 0.5 : 0.26),
    box.height - radius * (1 + (isFanned ? _fannedFloorRoom : _offerFloorRoom)),
  );

  Rect get ballRect => Rect.fromCircle(center: center, radius: radius);

  // 구매 전: (착지 x, 착지 y, 정점 높이) 상자 비율
  static const List<(double, double, double)> _offerShots =
      <(double, double, double)>[
        (0.95, 0.56, 0.14),
        (0.87, 0.64, 0.25),
        (0.97, 0.47, 0.34),
        (0.78, 0.70, 0.18),
        (0.92, 0.72, 0.43),
        (0.70, 0.60, 0.09),
      ];

  ProLine lineAt(int index, String presetId) {
    final (Offset end, double apexY) = isFanned
        ? _fanTarget(index)
        : _offerTarget(index);
    // 선은 자기가 나아가는 방향의 공 가장자리에서 솟음 (공이 시작점을 덮음)
    final double rise = (center.dy + end.dy) / 2 - apexY;
    final Offset heading = Offset(
      (end.dx - center.dx) * 0.28,
      (end.dy - center.dy) * 0.28 - rise * 0.73,
    );
    final Offset start =
        center + heading / heading.distance * radius * _launchDepth;
    return (
      curve: proArcCurve(box, start: start, end: end, apexY: apexY),
      style: proSceneStyle(presetId),
    );
  }

  (Offset, double) _offerTarget(int index) {
    final (double x, double y, double apex) = _offerShots[index];
    return (Offset(box.width * x, box.height * y), box.height * apex);
  }

  /// 좌우 번갈아, 가운데에서 바깥으로 벌어짐
  (Offset, double) _fanTarget(int index) {
    final double side = index.isEven ? 1 : -1;
    final double spread = 0.34 + (index ~/ 2) * 0.069;
    // 가장 높은 선도 시트 손잡이 아래에서 끝남
    final double apex = 0.1 + (index * 7 % 11) * 0.028;
    return (
      Offset(
        center.dx + side * box.width * 0.5 * spread,
        box.height * (0.48 + (index * 5 % 9) * 0.035),
      ),
      box.height * apex,
    );
  }
}

/// 다 솟은 선을 쌓아 둔 그림 한 장 (끝난 선은 매 프레임 다시 그리지 않음)
class _BakedLines {
  ui.Image? image;
  int count = 0;
  Size? box;

  void update(Size size, double pixelRatio, List<ProLine> finished) {
    if (box != size || finished.length < count) dispose();
    box = size;
    while (count < finished.length) {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      final ui.Image? previous = image;
      if (previous != null) canvas.drawImage(previous, Offset.zero, Paint());
      canvas.scale(pixelRatio);
      proLinePainter(finished[count]).paint(canvas, size);
      final ui.Picture picture = recorder.endRecording();
      image = picture.toImageSync(
        (size.width * pixelRatio).ceil(),
        (size.height * pixelRatio).ceil(),
      );
      picture.dispose();
      previous?.dispose();
      count++;
    }
  }

  void dispose() {
    image?.dispose();
    image = null;
    count = 0;
  }
}

class _LinesPainter extends CustomPainter {
  _LinesPainter({
    required this.lines,
    required this.baked,
    required this.timing,
    required this.animation,
    required this.pixelRatio,
  }) : super(repaint: animation);

  final List<ProLine> lines;
  final _BakedLines baked;
  final _StageTiming timing;
  final AnimationController animation;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final double elapsed =
        animation.value * animation.duration!.inMicroseconds / 1e6;
    int finishedCount = 0;
    while (finishedCount < lines.length &&
        timing.progressOf(finishedCount, elapsed) >= 1) {
      finishedCount++;
    }
    baked.update(size, pixelRatio, lines.sublist(0, finishedCount));
    final ui.Image? image = baked.image;
    if (image != null) drawBakedProLines(canvas, size, image);
    for (int index = finishedCount; index < lines.length; index++) {
      final double progress = timing.progressOf(index, elapsed);
      if (progress <= 0) continue;
      proLinePainter(lines[index], progress: progress).paint(canvas, size);
    }
  }

  @override
  bool shouldRepaint(_LinesPainter oldDelegate) => true;
}

/// 솟는 선의 색이 공 윗면과 바닥에 약하게 비침
class _LineGlowPainter extends CustomPainter {
  _LineGlowPainter({
    required this.lines,
    required this.geometry,
    required this.timing,
    required this.animation,
  }) : super(repaint: animation);

  final List<ProLine> lines;
  final _StageGeometry geometry;
  final _StageTiming timing;
  final AnimationController animation;

  // 공·바닥에 비치는 빛의 진하기 (선 하나 기준)
  static const double _ballGlowOpacity = 0.42;
  static const double _floorGlowOpacity = 0.14;

  @override
  void paint(Canvas canvas, Size size) {
    final double elapsed =
        animation.value * animation.duration!.inMicroseconds / 1e6;
    final Rect ball = geometry.ballRect;
    // 선이 많으면 하나하나는 옅게 (겹쳐 더해져도 공이 하얗게 타지 않게)
    final double share = 1.6 / lines.length;
    canvas.save();
    canvas.clipPath(Path()..addOval(ball));
    for (int index = 0; index < lines.length; index++) {
      final double progress = timing.progressOf(index, elapsed);
      if (progress <= 0) continue;
      final Offset start = _toBox(lines[index].curve.positionAtProgress(0));
      final Color color = lines[index].style.color;
      canvas.drawCircle(
        start,
        geometry.radius * 0.8,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(start, geometry.radius * 0.8, <Color>[
            color.withValues(alpha: _ballGlowOpacity * progress * share),
            color.withValues(alpha: 0),
          ]),
      );
    }
    canvas.restore();
    for (int index = 0; index < lines.length; index++) {
      final double progress = timing.progressOf(index, elapsed);
      if (progress <= 0) continue;
      final Offset start = _toBox(lines[index].curve.positionAtProgress(0));
      final Rect floor = Rect.fromCenter(
        center: Offset(start.dx, ball.bottom),
        width: geometry.radius * 2.6,
        height: geometry.radius * 0.36,
      );
      final Color color = lines[index].style.color;
      canvas.save();
      // 원형 번짐을 바닥에 눕힘
      canvas.translate(floor.center.dx, floor.center.dy);
      canvas.scale(1, floor.height / floor.width);
      canvas.drawCircle(
        Offset.zero,
        floor.width / 2,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(Offset.zero, floor.width / 2, <Color>[
            color.withValues(alpha: _floorGlowOpacity * progress * share),
            color.withValues(alpha: 0),
          ]),
      );
      canvas.restore();
    }
  }

  Offset _toBox(Offset normalized) => Offset(
    normalized.dx * geometry.box.width,
    normalized.dy * geometry.box.height,
  );

  @override
  bool shouldRepaint(_LineGlowPainter oldDelegate) => true;
}
