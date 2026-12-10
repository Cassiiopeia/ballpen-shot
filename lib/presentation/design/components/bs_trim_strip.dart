import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../tokens/bs_spacing.dart';
import 'bs_film_reel.dart';
import 'bs_film_strip_painter.dart';
import 'bs_film_zoom.dart';
import 'bs_trim_frame_painter.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';

/// 자르기 필름 (애플 사진 앱 방식): 영상 전체를 한 줄에 맞춤 > 노란 테두리 + 양 끝 화살표 손잡이, 밖은 어둡게, 흰 재생 선
/// 손잡이를 끌어 구간 조절 (잡고 멈추면 확대), 그 밖을 누르거나 끌면 재생 위치 이동
class BsTrimStrip extends StatefulWidget {
  const BsTrimStrip({
    super.key,
    required this.progress,
    required this.range,
    required this.thumbnails,
    required this.onSeek,
    required this.onRangeDragged,
    required this.onRangeDragEnd,
    required this.semanticLabel,
  });

  // 재생 위치 (0..1)
  final double progress;
  // 남기는 구간 (0..1 시작·끝)
  final (double, double) range;
  final List<Uint8List> thumbnails;
  final ValueChanged<double> onSeek;
  // 손잡이를 끄는 중: 끄는 쪽이 시작인지, 그 자리 (0..1)
  final void Function(bool isStart, double progress) onRangeDragged;
  final VoidCallback onRangeDragEnd;
  final String semanticLabel;

  @override
  State<BsTrimStrip> createState() => _BsTrimStripState();
}

class _BsTrimStripState extends State<BsTrimStrip>
    with TickerProviderStateMixin {
  // 확대하지 않았을 때 한 줄의 칸 수
  static const int _restingCellCount = 9;
  static const double _handleWidth = BsSizes.trimHandleWidth;

  late final BsFilmHandleGrab _grab = BsFilmHandleGrab(
    tickerProvider: this,
    onChanged: () => setState(() {}),
  );

  @override
  void dispose() {
    _grab.dispose();
    super.dispose();
  }

  /// 칸 수만큼 영상 전체에서 고르게 뽑은 썸네일 (확대하면 칸이 늘어 비율 유지)
  List<Uint8List> _pickThumbnails(int cellCount) {
    final int total = widget.thumbnails.length;
    if (total == 0) return const <Uint8List>[];
    return <Uint8List>[
      for (int index = 0; index < cellCount; index++)
        widget.thumbnails[((index + 0.5) * total / cellCount).floor()],
    ];
  }

  /// 손잡이를 눌렀으면 잡음 (가까운 쪽)
  void _onPointerDown(double localX, BsFilmViewport viewport) {
    final (double start, double end) = widget.range;
    final double startX = viewport.left + start * viewport.width;
    final double endX = viewport.left + end * viewport.width;
    final double startDistance = (localX - (startX - _handleWidth / 2)).abs();
    final double endDistance = (localX - (endX + _handleWidth / 2)).abs();
    if (math.min(startDistance, endDistance) > BsSizes.touchTarget / 2) return;
    final bool isStart = startDistance <= endDistance;
    _grab.grab(
      isStart: isStart,
      pointerX: localX,
      handleProgress: isStart ? start : end,
      viewport: viewport,
    );
  }

  void _onPointerReleased() {
    final bool isGrabbed = _grab.isStart != null;
    _grab.release();
    if (isGrabbed) widget.onRangeDragEnd();
  }

  void _onDragUpdate(DragUpdateDetails details, BsFilmViewport viewport) {
    if (_grab.isStart case final bool isStart) {
      widget.onRangeDragged(
        isStart,
        _grab.moveTo(details.localPosition.dx, details.delta.dx),
      );
      return;
    }
    _seekTo(details.localPosition.dx, viewport);
  }

  void _seekTo(double localX, BsFilmViewport viewport) =>
      widget.onSeek(((localX - viewport.left) / viewport.width).clamp(0, 1));

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      slider: true,
      label: widget.semanticLabel,
      value: PercentLabelFormatter.format(widget.progress.clamp(0, 1)),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final BsFilmViewport fitted = (
            left: _handleWidth,
            width: constraints.maxWidth - _handleWidth * 2,
          );
          final BsFilmViewport viewport = _grab.resolve(fitted);
          return Listener(
            onPointerDown: (PointerDownEvent event) =>
                _onPointerDown(event.localPosition.dx, fitted),
            onPointerUp: (_) => _onPointerReleased(),
            onPointerCancel: (_) => _onPointerReleased(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (TapUpDetails details) {
                if (!_grab.hasZoomed) {
                  _seekTo(details.localPosition.dx, viewport);
                }
              },
              onHorizontalDragUpdate: (DragUpdateDetails details) =>
                  _onDragUpdate(details, viewport),
              child: _buildTrack(
                viewport,
                cellCount: math.max(
                  1,
                  (_restingCellCount * viewport.width / fitted.width).round(),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTrack(BsFilmViewport viewport, {required int cellCount}) {
    return SizedBox(
      height: BsSizes.touchTarget,
      child: ClipRect(
        child: CustomPaint(
          foregroundPainter: BsTrimFramePainter(
            viewport: viewport,
            range: widget.range,
            progress: widget.progress,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: (BsSizes.touchTarget - BsSizes.zoomedFilmHeight) / 2,
            ),
            child: BsFilmReel(
              viewport: viewport,
              height: BsSizes.zoomedFilmHeight,
              cellCount: cellCount,
              thumbnails: _pickThumbnails(cellCount),
              painter: const BsFilmStripPainter(
                bands: <(double, double)>[],
                markers: <double>[],
                hintMarkers: <double>[],
                selectedHintIndex: null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
