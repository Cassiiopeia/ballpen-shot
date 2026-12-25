import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// 보관함 칸의 궤적: 그림 한 장으로 구워 스크롤 프레임마다 다시 계산하지 않음 (#731)
/// 선을 매번 그리면 타구마다 saveLayer 가 생겨 느린 기기에서 스크롤 프레임이 예산을 넘음
/// 칸 크기·화면 배율·선 내용(CustomPainter.shouldRepaint)이 바뀔 때만 다시 구움
/// 칸에 보이는 부분만 굽고, 다른 화면에 가려지면 그림을 버림 (그래픽 메모리, #777)
class ShotTileTrajectoryImage extends StatefulWidget {
  const ShotTileTrajectoryImage({
    super.key,
    required this.painters,
    required this.visibleSize,
  });

  // 아래부터 차례로 그릴 타구 선
  final List<CustomPainter> painters;

  // 가운데 기준으로 화면에 보이는 크기 (선을 그리는 좌표는 위젯 전체 크기)
  final Size visibleSize;

  @override
  State<ShotTileTrajectoryImage> createState() =>
      _ShotTileTrajectoryImageState();
}

class _ShotTileTrajectoryImageState extends State<ShotTileTrajectoryImage> {
  ui.Image? _image;
  List<CustomPainter> _bakedPainters = const <CustomPainter>[];
  Size _bakedSize = Size.zero;
  Size _bakedVisibleSize = Size.zero;
  double _bakedPixelRatio = 0;
  // 구운 그림의 왼쪽 위 자리 (화면 픽셀 경계에 맞춘 논리 좌표)
  Offset _bakedOffset = Offset.zero;

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 불투명한 화면 아래에 깔린 동안(TickerMode 꺼짐)은 그림 없음, 돌아오면 다시 구움
    if (!TickerMode.of(context)) {
      _image?.dispose();
      _image = null;
      return const SizedBox.shrink();
    }
    final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = constraints.biggest;
        if (size.isEmpty || widget.painters.isEmpty) {
          return const SizedBox.shrink();
        }
        if (_isStale(size, pixelRatio)) _bake(size, pixelRatio);
        final ui.Image image = _image!;
        // 그림 1픽셀 = 화면 1픽셀 (올림으로 생긴 여분은 늘리지 않고 넘침)
        return Transform.translate(
          offset: _bakedOffset,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: 0,
            minHeight: 0,
            maxWidth: image.width / pixelRatio,
            maxHeight: image.height / pixelRatio,
            child: RawImage(image: image, scale: pixelRatio),
          ),
        );
      },
    );
  }

  bool _isStale(Size size, double pixelRatio) {
    if (_image == null ||
        size != _bakedSize ||
        widget.visibleSize != _bakedVisibleSize ||
        pixelRatio != _bakedPixelRatio ||
        widget.painters.length != _bakedPainters.length) {
      return true;
    }
    for (int index = 0; index < widget.painters.length; index++) {
      if (widget.painters[index].shouldRepaint(_bakedPainters[index])) {
        return true;
      }
    }
    return false;
  }

  /// 선을 화면 배율 크기로 한 번 그려 보관 (보이는 부분만)
  void _bake(Size size, double pixelRatio) {
    final Rect visiblePixels = _toVisiblePixels(size, pixelRatio);
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder)
      ..translate(-visiblePixels.left, -visiblePixels.top)
      ..scale(pixelRatio);
    for (final CustomPainter painter in widget.painters) {
      painter.paint(canvas, size);
    }
    final ui.Picture picture = recorder.endRecording();
    _image?.dispose();
    _image = picture.toImageSync(
      visiblePixels.width.toInt(),
      visiblePixels.height.toInt(),
    );
    picture.dispose();
    _bakedPainters = widget.painters;
    _bakedSize = size;
    _bakedVisibleSize = widget.visibleSize;
    _bakedOffset = visiblePixels.topLeft / pixelRatio;
    _bakedPixelRatio = pixelRatio;
  }

  /// 가운데 보이는 영역 > 화면 픽셀 사각형 (바깥쪽 정수 픽셀로 넓힘)
  Rect _toVisiblePixels(Size size, double pixelRatio) {
    final Rect visible = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: math.min(widget.visibleSize.width, size.width),
      height: math.min(widget.visibleSize.height, size.height),
    );
    return Rect.fromLTRB(
      (visible.left * pixelRatio).floorToDouble(),
      (visible.top * pixelRatio).floorToDouble(),
      (visible.right * pixelRatio).ceilToDouble(),
      (visible.bottom * pixelRatio).ceilToDouble(),
    );
  }
}
