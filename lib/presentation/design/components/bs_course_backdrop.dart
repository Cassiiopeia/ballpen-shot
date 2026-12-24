import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import 'bs_illustration.dart';

/// 골프장 장면 바탕: 밤하늘 + 코스 그림(폭 맞춤, 아래 정렬), swing 값으로 캐릭터가 한 번 휘두름
class BsCourseBackdrop extends StatefulWidget {
  const BsCourseBackdrop({super.key, this.swing, this.child});

  // 0 쉬는 자세, 0~1 휘두르는 중
  final Animation<double>? swing;
  // 장면 위에 그릴 것 (선)
  final Widget? child;

  // 코스 그림 원본 크기 (px)
  static const Size _sourceSize = Size(1024, 576);
  // 그림 안 공이 떠나는 자리 (원본 폭·높이 비율)
  static const Offset _teeRatio = Offset(0.245, 0.855);

  /// 상자 안에서 코스 그림이 놓이는 자리
  static Rect sceneRectFor(Size box) {
    final double height = box.width * _sourceSize.height / _sourceSize.width;
    return Rect.fromLTWH(0, box.height - height, box.width, height);
  }

  /// 상자 좌표의 출발점
  static Offset teeFor(Size box) {
    final Rect scene = sceneRectFor(box);
    return Offset(
      scene.left + scene.width * _teeRatio.dx,
      scene.top + scene.height * _teeRatio.dy,
    );
  }

  @override
  State<BsCourseBackdrop> createState() => _BsCourseBackdropState();
}

class _BsCourseBackdropState extends State<BsCourseBackdrop> {
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener((
    ImageInfo info,
    bool isSynchronous,
  ) {
    if (!mounted) return;
    setState(() {
      _courseImage?.dispose();
      _courseImage = info.image;
    });
  });
  ui.Image? _courseImage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ImageStream stream = AssetImage(
      BsIllustrationKind.trajectoryPreviewScene.assetPath,
    ).resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _courseImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CoursePainter(_courseImage, widget.swing),
      child: widget.child,
    );
  }
}

class _CoursePainter extends CustomPainter {
  _CoursePainter(this.image, this.swing) : super(repaint: swing);

  final ui.Image? image;
  final Animation<double>? swing;

  // 원본에서 캐릭터가 있는 정사각 영역, 몸통 중심 (px)
  static const Rect _golferSource = Rect.fromLTWH(30, 305, 230, 230);
  static const Offset _golferPivot = Offset(145, 520);
  // 휘두를 때 최대 기울기(라디안)·눌림 비율
  static const double _swingTilt = 0.13;
  static const double _swingStretch = 0.07;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawColor(BsColors.proSky, BlendMode.srcOver);
    final ui.Image? course = image;
    if (course != null) {
      final Rect scene = BsCourseBackdrop.sceneRectFor(size);
      canvas.drawImageRect(
        course,
        Offset.zero & Size(course.width.toDouble(), course.height.toDouble()),
        scene,
        Paint()..filterQuality = FilterQuality.medium,
      );
      _drawSwing(canvas, course, scene);
    }
    canvas.restore();
  }

  /// 캐릭터 영역만 기울여 덧그림 (가장자리는 흐리게 섞음)
  void _drawSwing(Canvas canvas, ui.Image course, Rect scene) {
    final double swingProgress = swing?.value ?? 0;
    if (swingProgress <= 0 || swingProgress >= 1) return;
    final double bend = math.sin(swingProgress * math.pi);
    final double scale = scene.width / BsCourseBackdrop._sourceSize.width;
    final Offset pivot = scene.topLeft + _golferPivot * scale;
    final Rect target = Rect.fromLTWH(
      (_golferSource.left - _golferPivot.dx) * scale,
      (_golferSource.top - _golferPivot.dy) * scale,
      _golferSource.width * scale,
      _golferSource.height * scale,
    );
    canvas
      ..save()
      ..translate(pivot.dx, pivot.dy)
      ..rotate(_swingTilt * bend)
      ..scale(1 + _swingStretch * bend, 1 - _swingStretch * bend)
      ..saveLayer(target, Paint())
      ..drawImageRect(course, _golferSource, target, Paint())
      ..drawRect(
        target,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.radial(
            target.center,
            target.width / 2,
            const <Color>[BsColors.accent, BsColors.transparent],
            const <double>[0.7, 1],
          ),
      )
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_CoursePainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.swing != swing;
}
