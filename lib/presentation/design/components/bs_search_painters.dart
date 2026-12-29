import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_spacing.dart';

/// 가운데에 비율 유지로 놓인 영상 자리
Rect toContainedRect(Size size, double aspectRatio) {
  final double width = math.min(size.width, size.height * aspectRatio);
  return Alignment.center.inscribe(
    Size(width, width / aspectRatio),
    Offset.zero & size,
  );
}

Rect _toSource(ui.Image image) =>
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

/// 영상 가장자리를 배경에 녹임: 빈칸이 생긴 방향만 (saveLayer 안에서 dstIn)
/// 마스크는 영상보다 넓게 덮음 (경계 픽셀이 남아 얇은 테두리가 생기지 않게)
void _featherEdges(Canvas canvas, Size size, Rect video) {
  final bool hasSideBars = video.width < size.width - 1;
  final Offset start = hasSideBars ? video.centerLeft : video.topCenter;
  final Offset end = hasSideBars ? video.centerRight : video.bottomCenter;
  final double length = (end - start).distance;
  if (length == 0) return;
  final double edge = math.min(0.5, BsSizes.searchEdgeFeather / length);
  canvas.drawRect(
    video.inflate(_maskOverdraw),
    Paint()
      ..isAntiAlias = false
      ..blendMode = BlendMode.dstIn
      ..shader = ui.Gradient.linear(
        start,
        end,
        const <Color>[
          BsColors.transparent,
          BsColors.accent,
          BsColors.accent,
          BsColors.transparent,
        ],
        <double>[0, edge, 1 - edge, 1],
      ),
  );
}

const double _maskOverdraw = 2;

// 밝기 가중 흑백
const ColorFilter _grayscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// 한 번만 그려 두는 장면 두 장: 어두운 무채색, 제 색 (바탕은 작게 받은 같은 장면, 흐림 필터 없음)
/// 움직이는 동안에는 이 그림만 옮겨 그려 분석에 쓸 시간을 빼앗지 않음
class BsSearchPlates {
  BsSearchPlates({
    required this.image,
    required ui.Image backdrop,
    required double aspectRatio,
    required this.size,
    required this.pixelRatio,
  }) : dim = _bake(image, backdrop, aspectRatio, size, pixelRatio, false),
       color = _bake(image, backdrop, aspectRatio, size, pixelRatio, true);

  final ui.Image image;
  final Size size;
  final double pixelRatio;
  final ui.Image dim;
  final ui.Image color;

  void dispose() {
    dim.dispose();
    color.dispose();
  }

  static ui.Image _bake(
    ui.Image image,
    ui.Image backdrop,
    double aspectRatio,
    Size size,
    double pixelRatio,
    bool isColored,
  ) {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder)..scale(pixelRatio);
    final Rect stage = Offset.zero & size;
    final FittedSizes cover = applyBoxFit(
      BoxFit.cover,
      _toSource(backdrop).size,
      size,
    );
    canvas
      ..clipRect(stage)
      ..drawImageRect(
        backdrop,
        Alignment.center.inscribe(cover.source, _toSource(backdrop)),
        stage,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..drawRect(stage, Paint()..color = BsColors.searchBackdropDim);
    final Rect video = toContainedRect(size, aspectRatio);
    canvas
      ..saveLayer(video.inflate(_maskOverdraw), Paint())
      ..drawImageRect(
        image,
        _toSource(image),
        video,
        isColored ? Paint() : (Paint()..colorFilter = _grayscale),
      );
    if (!isColored) {
      canvas.drawRect(video, Paint()..color = BsColors.searchSceneDim);
    }
    _featherEdges(canvas, size, video);
    canvas.restore();
    final ui.Picture picture = recorder.endRecording();
    final ui.Image plate = picture.toImageSync(
      (size.width * pixelRatio).ceil(),
      (size.height * pixelRatio).ceil(),
    );
    picture.dispose();
    return plate;
  }
}

/// 바탕: 어두운 장면 위에 찾은 만큼 제 색
class BsSearchBasePainter extends CustomPainter {
  const BsSearchBasePainter({required this.plates, required this.colorAmount});

  final BsSearchPlates plates;
  // 0 어두운 무채색, 1 제 색
  final double colorAmount;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect stage = Offset.zero & size;
    canvas.drawImageRect(plates.dim, _toSource(plates.dim), stage, Paint());
    if (colorAmount <= 0) return;
    canvas.drawImageRect(
      plates.color,
      _toSource(plates.color),
      stage,
      Paint()..color = BsColors.accent.withValues(alpha: colorAmount),
    );
  }

  @override
  bool shouldRepaint(BsSearchBasePainter oldDelegate) =>
      oldDelegate.plates != plates || oldDelegate.colorAmount != colorAmount;
}

/// 빛 한 점: 닿은 곳만 제 색, 가장자리는 흐림 (빛 둘레의 작은 겹 하나만 다시 그림)
class BsSearchLightPainter extends CustomPainter {
  BsSearchLightPainter({
    required this.plates,
    required this.aspectRatio,
    required this.seconds,
    required this.strength,
  }) : super(repaint: seconds);

  final BsSearchPlates plates;
  final double aspectRatio;
  final ValueNotifier<double> seconds;
  // 0 꺼짐, 1 켜짐
  final double strength;

  /// 시간 > 영상 안 빛 자리(비율): 주기가 서로 안 맞는 흔들림을 겹쳐 같은 길이 눈에 안 띔,
  /// 주로 하늘, 가끔 공 출발점 가까이
  static Offset toPosition(double time) {
    final double x =
        0.5 + 0.2 * math.sin(time * 0.53) + 0.1 * math.sin(time * 1.31 + 1);
    final double dip = math.pow(math.max(0, math.sin(time * 0.29)), 6) * 0.42;
    final double y =
        0.3 +
        0.14 * math.sin(time * 0.41 + 2) +
        0.07 * math.sin(time * 0.97) +
        dip;
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    final Rect video = toContainedRect(size, aspectRatio);
    final Offset at = toPosition(seconds.value);
    // 좁은 세로 영상에서는 영상 폭에 맞춰 작게
    final double radius = math.min(
      size.height * BsSizes.searchLightRadiusFraction,
      video.width * BsSizes.searchLightMaximumWidthFraction,
    );
    // 빛 원이 영상 밖으로 나가지 않게: 경계에서 잘리면 네모난 덩어리로 보임
    final Offset center =
        video.topLeft +
        Offset(
          radius + math.max(0, video.width - radius * 2) * at.dx,
          radius +
              math.max(0, video.height - radius * 2) * at.dy.clamp(0.0, 1.0),
        );
    final Rect bounds = Rect.fromCircle(
      center: center,
      radius: radius + _maskOverdraw,
    ).intersect(Offset.zero & size);
    if (bounds.isEmpty) return;
    final double ratio = plates.pixelRatio;
    canvas
      ..saveLayer(bounds, Paint())
      ..drawImageRect(
        plates.color,
        Rect.fromLTRB(
          bounds.left * ratio,
          bounds.top * ratio,
          bounds.right * ratio,
          bounds.bottom * ratio,
        ),
        bounds,
        Paint(),
      )
      ..drawRect(
        bounds.inflate(_maskOverdraw),
        Paint()
          ..isAntiAlias = false
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.radial(
            center,
            radius,
            <Color>[
              BsColors.accent.withValues(alpha: strength),
              BsColors.accent.withValues(alpha: 0.55 * strength),
              BsColors.transparent,
            ],
            const <double>[0, 0.55, 1],
          ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(BsSearchLightPainter oldDelegate) =>
      oldDelegate.plates != plates || oldDelegate.strength != strength;
}

/// 찾은 점: 공이 간 순서대로 켜지며 짧게 번졌다 줄어듦
class BsSearchPointsPainter extends CustomPainter {
  const BsSearchPointsPainter({
    required this.points,
    required this.progress,
    required this.opacity,
  });

  // 영상 안 비율 좌표, 시간 순서
  final List<Offset> points;
  // 0..1: 켜진 비율
  final double progress;
  final double opacity;

  static const double _bloomRadius = 11;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0 || points.isEmpty) return;
    final double lit = progress * points.length;
    for (int index = 0; index < points.length && index < lit; index++) {
      final Offset point = Offset(
        points[index].dx * size.width,
        points[index].dy * size.height,
      );
      // 켜진 뒤 두 점이 더 켜지는 동안 번짐이 줄어듦
      final double age = ((lit - index) / 2).clamp(0, 1);
      if (age < 1) {
        canvas.drawCircle(
          point,
          _bloomRadius - (_bloomRadius - BsSizes.searchPointRadius) * age,
          Paint()
            ..color = BsColors.accent.withValues(alpha: 0.55 * opacity)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
      }
      canvas.drawCircle(
        point,
        BsSizes.searchPointRadius,
        Paint()..color = BsColors.accent.withValues(alpha: opacity),
      );
    }
  }

  @override
  bool shouldRepaint(BsSearchPointsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.opacity != opacity;
}

/// 선을 공이 간 순서대로 드러내는 자르기: 표본을 따라 둥근 자리를 이어 붙임
class BsPathRevealClipper extends CustomClipper<Path> {
  const BsPathRevealClipper({required this.paths, required this.progress});

  // 타구마다 영상 안 비율 좌표 표본
  final List<List<Offset>> paths;
  final double progress;

  static const double _revealRadius = 18;

  @override
  Path getClip(Size size) {
    if (progress >= 1) return Path()..addRect(Offset.zero & size);
    final Path reveal = Path();
    for (final List<Offset> samples in paths) {
      final int count = (samples.length * progress).floor();
      for (int index = 0; index < count; index++) {
        reveal.addOval(
          Rect.fromCircle(
            center: Offset(
              samples[index].dx * size.width,
              samples[index].dy * size.height,
            ),
            radius: _revealRadius,
          ),
        );
      }
    }
    return reveal;
  }

  @override
  bool shouldReclip(BsPathRevealClipper oldClipper) =>
      oldClipper.progress != progress;
}
