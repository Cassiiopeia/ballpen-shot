import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 위아래가 남는 영상의 바탕: 장면 위·아래 가장자리 색에서 이어지는 은은한 세로 그라데이션
class ExportStageBackdrop extends StatefulWidget {
  const ExportStageBackdrop({
    super.key,
    required this.frameBytes,
    required this.videoTopFraction,
    required this.videoBottomFraction,
  });

  // 장면 JPEG (null: 아직 못 읽음)
  final Uint8List? frameBytes;
  // 화면 높이에서 영상이 시작·끝나는 자리 (0..1)
  final double videoTopFraction;
  final double videoBottomFraction;

  @override
  State<ExportStageBackdrop> createState() => _ExportStageBackdropState();
}

class _ExportStageBackdropState extends State<ExportStageBackdrop> {
  // 장면을 이만큼 작게 풀어 가장자리 줄의 평균색을 냄 (px)
  static const int _sampleSidePixels = 8;
  // 바탕색에 섞는 장면 색의 몫: 영상과 만나는 곳, 화면 위 끝
  static const double _edgeStrength = 0.55;
  static const double _farStrength = 0.18;
  // 영상 아래에서 바탕색까지 녹는 길이 (화면 높이 비율)
  static const double _bottomFadeFraction = 0.25;

  ({Color top, Color bottom})? _edgeColors;

  @override
  void initState() {
    super.initState();
    unawaited(_readEdgeColors());
  }

  @override
  void didUpdateWidget(ExportStageBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.frameBytes, widget.frameBytes)) {
      unawaited(_readEdgeColors());
    }
  }

  /// 장면 작게 풀기 > 맨 윗줄·아랫줄 평균색
  Future<void> _readEdgeColors() async {
    final Uint8List? bytes = widget.frameBytes;
    if (bytes == null) return;
    final ui.Codec codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: _sampleSidePixels,
      targetHeight: _sampleSidePixels,
    );
    final ui.Image sample = (await codec.getNextFrame()).image;
    final ByteData? pixels = await sample.toByteData();
    codec.dispose();
    sample.dispose();
    if (pixels == null || !mounted || !identical(bytes, widget.frameBytes)) {
      return;
    }
    setState(
      () => _edgeColors = (
        top: _averageRowColor(pixels, 0),
        bottom: _averageRowColor(pixels, _sampleSidePixels - 1),
      ),
    );
  }

  static Color _averageRowColor(ByteData pixels, int row) {
    int red = 0;
    int green = 0;
    int blue = 0;
    for (int column = 0; column < _sampleSidePixels; column++) {
      // RGBA 4바이트
      final int offset = (row * _sampleSidePixels + column) * 4;
      red += pixels.getUint8(offset);
      green += pixels.getUint8(offset + 1);
      blue += pixels.getUint8(offset + 2);
    }
    return Color.fromARGB(
      0xff,
      red ~/ _sampleSidePixels,
      green ~/ _sampleSidePixels,
      blue ~/ _sampleSidePixels,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ({Color top, Color bottom})? edges = _edgeColors;
    if (edges == null) return const ColoredBox(color: BsColors.background);
    Color mix(Color color, double strength) =>
        Color.lerp(BsColors.background, color, strength)!;
    final double bottom = widget.videoBottomFraction.clamp(0, 1);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            mix(edges.top, _farStrength),
            mix(edges.top, _edgeStrength),
            mix(edges.bottom, _edgeStrength),
            BsColors.background,
          ],
          stops: <double>[
            0,
            widget.videoTopFraction.clamp(0, bottom),
            bottom,
            (bottom + _bottomFadeFraction).clamp(bottom, 1),
          ],
        ),
      ),
    );
  }
}
