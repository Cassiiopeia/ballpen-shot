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
void featherEdges(Canvas canvas, Size size, Rect video) {
  final bool hasSideBars = video.width < size.width - 1;
  final Offset start = hasSideBars ? video.centerLeft : video.topCenter;
  final Offset end = hasSideBars ? video.centerRight : video.bottomCenter;
  final double length = (end - start).distance;
  if (length == 0) return;
  final double edge = math.min(0.5, BsSizes.searchEdgeFeather / length);
  canvas.drawRect(
    video,
    Paint()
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

/// 바탕: 작게 받은 같은 장면으로 폭 채움(흐림 필터 없음) > 색 뺀 어두운 영상 > 찾은 만큼 제 색
class BsSearchBasePainter extends CustomPainter {
  const BsSearchBasePainter({
    required this.image,
    required this.backdrop,
    required this.aspectRatio,
    required this.colorAmount,
  });

  final ui.Image image;
  final ui.Image backdrop;
  final double aspectRatio;
  // 0 어두운 무채색, 1 제 색
  final double colorAmount;

  // 밝기 가중 흑백
  static const ColorFilter _grayscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  void paint(Canvas canvas, Size size) {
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
      ..saveLayer(video, Paint())
      ..drawImageRect(
        image,
        _toSource(image),
        video,
        Paint()..colorFilter = _grayscale,
      )
      ..drawRect(video, Paint()..color = BsColors.searchSceneDim);
    if (colorAmount > 0) {
      canvas.drawImageRect(
        image,
        _toSource(image),
        video,
        Paint()..color = BsColors.accent.withValues(alpha: colorAmount),
      );
    }
    featherEdges(canvas, size, video);
    canvas.restore();
  }

  @override
  bool shouldRepaint(BsSearchBasePainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.colorAmount != colorAmount ||
      oldDelegate.aspectRatio != aspectRatio;
}

/// 빛 한 점: 닿은 곳만 제 색, 가장자리는 흐림 (빛 둘레만 다시 그림)
class BsSearchLightPainter extends CustomPainter {
  BsSearchLightPainter({
    required this.image,
    required this.aspectRatio,
    required this.seconds,
    required this.strength,
  }) : super(repaint: seconds);

  final ui.Image image;
  final double aspectRatio;
  final ValueNotifier<double> seconds;
  // 0 꺼짐, 1 켜짐
  final double strength;

  /// 시간 > 영상 안 빛 자리(비율): 주기가 서로 안 맞는 흔들림을 겹쳐 같은 길이 눈에 안 띔,
  /// 주로 하늘, 가끔 공 출발점 가까이
  static Offset toPosition(double time) {
    final double x =
        0.5 + 0.27 * math.sin(time * 0.53) + 0.13 * math.sin(time * 1.31 + 1);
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
    final Offset center =
        video.topLeft + Offset(video.width * at.dx, video.height * at.dy);
    final double radius = size.height * BsSizes.searchLightRadiusFraction;
    final Rect bounds = Rect.fromCircle(
      center: center,
      radius: radius,
    ).intersect(video);
    if (bounds.isEmpty) return;
    canvas
      ..saveLayer(bounds, Paint())
      ..drawImageRect(image, _toSource(image), video, Paint())
      ..drawRect(
        bounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.radial(
            center,
            radius,
            <Color>[
              BsColors.accent.withValues(alpha: strength),
              BsColors.accent.withValues(alpha: 0.85 * strength),
              BsColors.transparent,
            ],
            const <double>[0, 0.35, 1],
          ),
      );
    featherEdges(canvas, size, video);
    canvas.restore();
  }

  @override
  bool shouldRepaint(BsSearchLightPainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.strength != strength;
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
