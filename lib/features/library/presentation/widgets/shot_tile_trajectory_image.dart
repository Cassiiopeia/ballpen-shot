import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// 보관함 칸의 궤적: 그림 한 장으로 구워 스크롤 프레임마다 다시 계산하지 않음 (#731)
/// 선을 매번 그리면 타구마다 saveLayer 가 생겨 느린 기기에서 스크롤 프레임이 예산을 넘음
/// 칸 크기·화면 배율·선 내용(CustomPainter.shouldRepaint)이 바뀔 때만 다시 구움
class ShotTileTrajectoryImage extends StatefulWidget {
  const ShotTileTrajectoryImage({super.key, required this.painters});

  // 아래부터 차례로 그릴 타구 선
  final List<CustomPainter> painters;

  @override
  State<ShotTileTrajectoryImage> createState() =>
      _ShotTileTrajectoryImageState();
}

class _ShotTileTrajectoryImageState extends State<ShotTileTrajectoryImage> {
  ui.Image? _image;
  List<CustomPainter> _bakedPainters = const <CustomPainter>[];
  Size _bakedSize = Size.zero;
  double _bakedPixelRatio = 0;

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
        return OverflowBox(
          alignment: Alignment.topLeft,
          maxWidth: image.width / pixelRatio,
          maxHeight: image.height / pixelRatio,
          child: RawImage(image: image, scale: pixelRatio),
        );
      },
    );
  }

  bool _isStale(Size size, double pixelRatio) {
    if (_image == null ||
        size != _bakedSize ||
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

  /// 선을 화면 배율 크기로 한 번 그려 보관
  void _bake(Size size, double pixelRatio) {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder)..scale(pixelRatio);
    for (final CustomPainter painter in widget.painters) {
      painter.paint(canvas, size);
    }
    final ui.Picture picture = recorder.endRecording();
    _image?.dispose();
    _image = picture.toImageSync(
      (size.width * pixelRatio).ceil(),
      (size.height * pixelRatio).ceil(),
    );
    picture.dispose();
    _bakedPainters = widget.painters;
    _bakedSize = size;
    _bakedPixelRatio = pixelRatio;
  }
}
