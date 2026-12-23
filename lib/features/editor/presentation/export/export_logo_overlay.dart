import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ballpen_shot/features/editor/application/export_logo.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';

/// 로고 겹침 그림: 영상 전체 크기 투명 PNG 에 로고를 모서리에 맞춰 그림 (좌우 반전이면 미리 뒤집음)
class ExportLogoOverlayWriter implements LogoOverlayRasterizer {
  const ExportLogoOverlayWriter(this.logo);

  final ExportLogo logo;

  // 영상 가로·세로 대비 로고 최대 크기, 짧은 변 대비 가장자리 여백
  static const double maximumWidthFraction = 0.22;
  static const double maximumHeightFraction = 0.14;
  static const double marginFraction = 0.04;

  /// 영상 크기와 로고 크기 > 놓을 자리
  static ui.Rect placeLogo({
    required ui.Size frame,
    required ui.Size image,
    required ExportLogoCorner corner,
  }) {
    final double scale = math.min(
      frame.width * maximumWidthFraction / image.width,
      frame.height * maximumHeightFraction / image.height,
    );
    final ui.Size size = ui.Size(image.width * scale, image.height * scale);
    final double margin = frame.shortestSide * marginFraction;
    final bool isLeft =
        corner == ExportLogoCorner.topLeft ||
        corner == ExportLogoCorner.bottomLeft;
    final bool isTop =
        corner == ExportLogoCorner.topLeft ||
        corner == ExportLogoCorner.topRight;
    return ui.Offset(
          isLeft ? margin : frame.width - margin - size.width,
          isTop ? margin : frame.height - margin - size.height,
        ) &
        size;
  }

  @override
  Future<void> writeToFile({
    required int widthPixels,
    required int heightPixels,
    required bool isMirrored,
    required String filePath,
  }) async {
    final ui.Codec codec = await ui.instantiateImageCodec(
      await File(logo.imagePath!).readAsBytes(),
    );
    final ui.Image source = (await codec.getNextFrame()).image;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    final ui.Size frame = ui.Size(
      widthPixels.toDouble(),
      heightPixels.toDouble(),
    );
    if (isMirrored) {
      canvas
        ..translate(frame.width, 0)
        ..scale(-1, 1);
    }
    final ui.Size sourceSize = ui.Size(
      source.width.toDouble(),
      source.height.toDouble(),
    );
    canvas.drawImageRect(
      source,
      ui.Offset.zero & sourceSize,
      placeLogo(frame: frame, image: sourceSize, corner: logo.corner),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(widthPixels, heightPixels);
    try {
      final pngBytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(filePath).writeAsBytes(pngBytes!.buffer.asUint8List());
    } finally {
      image.dispose();
      picture.dispose();
      source.dispose();
      codec.dispose();
    }
  }
}
