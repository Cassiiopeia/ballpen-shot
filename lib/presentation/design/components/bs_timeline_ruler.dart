import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import 'bs_glow_pulse.dart';
import 'bs_timeline_ruler_painter.dart';

/// 눈금자 조그: 현재 위치는 가운데에 고정, 눈금자를 좌우로 끌어 프레임 단위로 이동
/// 표시 3종: 강조(◆ 타구 임팩트), 암시(○ 분석 후보), 점(• 선택한 타구의 점), 각 선택 항목은 glow + 맥동
/// 끌 때는 손가락을 그대로 따라가고, 놓으면 관성 없이 가장 가까운 프레임에 멈춤
class BsTimelineRuler extends StatefulWidget {
  const BsTimelineRuler({
    super.key,
    required this.frameIndex,
    required this.framesPerSecond,
    required this.totalFrameCount,
    required this.onFrameChanged,
    this.emphasisFrames = const <int>[],
    this.emphasisLabels = const <String>[],
    this.selectedEmphasisIndex,
    this.hintFrames = const <int>[],
    this.selectedHintIndex,
    this.dotFrames = const <int>[],
    this.selectedDotIndex,
    this.semanticLabel = '프레임 이동',
  });

  final int frameIndex;
  final int framesPerSecond;
  final int totalFrameCount;
  // 끄는 동안 프레임이 바뀔 때마다 호출 (0..totalFrameCount)
  final ValueChanged<int> onFrameChanged;
  final List<int> emphasisFrames;
  // 강조 눈금 옆에 붙일 번호 (emphasisFrames와 같은 순서)
  final List<String> emphasisLabels;
  final int? selectedEmphasisIndex;
  final List<int> hintFrames;
  final int? selectedHintIndex;
  final List<int> dotFrames;
  final int? selectedDotIndex;
  final String semanticLabel;

  @override
  State<BsTimelineRuler> createState() => _BsTimelineRulerState();
}

class _BsTimelineRulerState extends State<BsTimelineRuler> {
  // 끄는 중의 소수 프레임 위치 (null: 끄는 중 아님)
  double? _dragFrame;
  double _dragStartFrame = 0;
  double _dragDistance = 0;
  int _lastNotifiedFrame = 0;

  bool get _hasSelectedMarker =>
      widget.selectedEmphasisIndex != null ||
      widget.selectedHintIndex != null ||
      widget.selectedDotIndex != null;

  void _onDragStart(DragStartDetails details) {
    _dragStartFrame = widget.frameIndex.toDouble();
    _dragDistance = 0;
    _lastNotifiedFrame = widget.frameIndex;
    setState(() => _dragFrame = _dragStartFrame);
  }

  /// 오른쪽으로 끌면 이전 프레임 (테이프를 당기는 방향)
  void _onDragUpdate(DragUpdateDetails details) {
    _dragDistance += details.delta.dx;
    final double nextFrame = clampDouble(
      _dragStartFrame - _dragDistance / BsSizes.rulerFramePixels,
      0,
      widget.totalFrameCount.toDouble(),
    );
    setState(() => _dragFrame = nextFrame);
    _notifyIfFrameChanged(nextFrame);
  }

  void _onDragFinished() {
    final double? dragFrame = _dragFrame;
    if (dragFrame == null) return;
    _notifyIfFrameChanged(dragFrame);
    setState(() => _dragFrame = null);
  }

  void _notifyIfFrameChanged(double frame) {
    final int roundedFrame = frame.round();
    if (roundedFrame == _lastNotifiedFrame) return;
    _lastNotifiedFrame = roundedFrame;
    widget.onFrameChanged(roundedFrame);
  }

  void _stepBy(int frameCount) {
    widget.onFrameChanged(
      (widget.frameIndex + frameCount).clamp(0, widget.totalFrameCount),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double displayedFrame = _dragFrame ?? widget.frameIndex.toDouble();
    return Semantics(
      container: true,
      slider: true,
      label: widget.semanticLabel,
      value: '${widget.frameIndex}',
      increasedValue: '${widget.frameIndex + 1}',
      decreasedValue: '${widget.frameIndex - 1}',
      onIncrease: () => _stepBy(1),
      onDecrease: () => _stepBy(-1),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: (_) => _onDragFinished(),
        onHorizontalDragCancel: _onDragFinished,
        child: BsGlowPulse(
          period: BsMotion.markerPulsePeriod,
          isActive: _hasSelectedMarker,
          builder: (BuildContext context, Animation<double> pulse) {
            return RepaintBoundary(
              child: CustomPaint(
                size: const Size(double.infinity, BsSizes.rulerHeight),
                painter: BsTimelineRulerPainter(
                  frame: displayedFrame,
                  framesPerSecond: widget.framesPerSecond,
                  totalFrameCount: widget.totalFrameCount,
                  emphasisFrames: widget.emphasisFrames,
                  emphasisLabels: widget.emphasisLabels,
                  selectedEmphasisIndex: widget.selectedEmphasisIndex,
                  hintFrames: widget.hintFrames,
                  selectedHintIndex: widget.selectedHintIndex,
                  dotFrames: widget.dotFrames,
                  selectedDotIndex: widget.selectedDotIndex,
                  pulse: pulse,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
