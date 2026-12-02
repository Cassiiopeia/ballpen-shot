import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';

/// 재생 위치 스크러버: 탭·수평 드래그 > 0..1 값, 드래그 중 트랙 굵어짐, 점 눈금·강조 눈금 표시
class BsScrubber extends StatefulWidget {
  const BsScrubber({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.markers = const <double>[],
    this.emphasisMarker,
    this.semanticLabel = '재생 위치',
  });

  // 현재 위치 (0..1)
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  // 찍은 점 위치 (0..1)
  final List<double> markers;
  // 강조할 한 지점 (0..1, 세로 눈금으로 표시. 예: 임팩트 시각)
  final double? emphasisMarker;
  final String semanticLabel;

  @override
  State<BsScrubber> createState() => _BsScrubberState();
}

class _BsScrubberState extends State<BsScrubber>
    with SingleTickerProviderStateMixin {
  // 접근성 증가·감소 1회 이동량
  static const double _semanticStep = 0.05;
  static const int _percentScale = 100;

  late final AnimationController _dragEmphasisController = AnimationController(
    vsync: this,
    duration: BsMotion.fast,
  );
  late final Animation<double> _dragEmphasis = CurvedAnimation(
    parent: _dragEmphasisController,
    curve: BsMotion.curve,
  );
  double _lastDragValue = 0;
  bool _isDragging = false;

  @override
  void dispose() {
    _dragEmphasisController.dispose();
    super.dispose();
  }

  /// 가로 위치 > 0..1 값
  double _toValue(double localX) {
    final double width = context.size?.width ?? 0;
    if (width <= 0) return 0;
    return clampDouble(localX / width, 0, 1);
  }

  void _onTapUp(TapUpDetails details) {
    final double tappedValue = _toValue(details.localPosition.dx);
    widget.onChangeStart?.call(tappedValue);
    widget.onChanged(tappedValue);
    widget.onChangeEnd?.call(tappedValue);
  }

  void _onDragStart(DragStartDetails details) {
    _isDragging = true;
    _lastDragValue = _toValue(details.localPosition.dx);
    _dragEmphasisController.forward();
    widget.onChangeStart?.call(_lastDragValue);
    widget.onChanged(_lastDragValue);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _lastDragValue = _toValue(details.localPosition.dx);
    widget.onChanged(_lastDragValue);
  }

  void _onDragFinished() {
    // 탭으로 판정돼 드래그가 시작되지 않은 취소는 무시
    if (!_isDragging) return;
    _isDragging = false;
    _dragEmphasisController.reverse();
    widget.onChangeEnd?.call(_lastDragValue);
  }

  /// 0..1 값 > 접근성 백분율 문구 (범위 밖은 끝값)
  String _toPercentLabel(double value) {
    return '${(clampDouble(value, 0, 1) * _percentScale).round()}%';
  }

  void _stepBy(double delta) {
    final double steppedValue = clampDouble(widget.value + delta, 0, 1);
    widget.onChangeStart?.call(steppedValue);
    widget.onChanged(steppedValue);
    widget.onChangeEnd?.call(steppedValue);
  }

  @override
  Widget build(BuildContext context) {
    final double clampedValue = clampDouble(widget.value, 0, 1);
    return Semantics(
      container: true,
      slider: true,
      label: widget.semanticLabel,
      value: _toPercentLabel(clampedValue),
      increasedValue: _toPercentLabel(clampedValue + _semanticStep),
      decreasedValue: _toPercentLabel(clampedValue - _semanticStep),
      onIncrease: () => _stepBy(_semanticStep),
      onDecrease: () => _stepBy(-_semanticStep),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: _onTapUp,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: (_) => _onDragFinished(),
        onHorizontalDragCancel: _onDragFinished,
        child: RepaintBoundary(
          child: CustomPaint(
            size: const Size(double.infinity, BsSizes.touchTarget),
            painter: _BsScrubberPainter(
              value: clampedValue,
              markers: widget.markers,
              emphasisMarker: widget.emphasisMarker,
              dragEmphasis: _dragEmphasis,
            ),
          ),
        ),
      ),
    );
  }
}

/// 스크러버 그림: 전체 트랙 > 진행 부분 > 강조 눈금 > 점 눈금
class _BsScrubberPainter extends CustomPainter {
  _BsScrubberPainter({
    required this.value,
    required this.markers,
    required this.emphasisMarker,
    required this.dragEmphasis,
  }) : super(repaint: dragEmphasis);

  static const double _trackHeight = 4;
  static const double _draggingTrackHeight = 8;
  static const double _markerRadius = 2.5;
  // 강조 눈금: 세로 길이와 굵기
  static const double _emphasisMarkerHeight = 18;
  static const double _emphasisMarkerWidth = 2.5;

  static final Paint _inactivePaint = Paint()
    ..color = BsColors.trackInactive
    ..strokeCap = StrokeCap.round;
  static final Paint _activePaint = Paint()
    ..color = BsColors.trackActive
    ..strokeCap = StrokeCap.round;
  static final Paint _markerPaint = Paint()..color = BsColors.accent;
  static final Paint _emphasisMarkerPaint = Paint()
    ..color = BsColors.accent
    ..strokeWidth = _emphasisMarkerWidth
    ..strokeCap = StrokeCap.round;

  final double value;
  final List<double> markers;
  final double? emphasisMarker;
  // 0: 기본 굵기, 1: 드래그 중 굵기
  final Animation<double> dragEmphasis;

  @override
  void paint(Canvas canvas, Size size) {
    final double trackHeight = lerpDouble(
      _trackHeight,
      _draggingTrackHeight,
      dragEmphasis.value,
    )!;
    final double centerY = size.height / 2;
    // 둥근 끝이 영역 밖으로 나가지 않게 안쪽으로
    final double startX = trackHeight / 2;
    final double endX = size.width - trackHeight / 2;
    if (endX <= startX) return;

    _inactivePaint.strokeWidth = trackHeight;
    _activePaint.strokeWidth = trackHeight;
    canvas.drawLine(
      Offset(startX, centerY),
      Offset(endX, centerY),
      _inactivePaint,
    );
    if (value > 0) {
      canvas.drawLine(
        Offset(startX, centerY),
        Offset(lerpDouble(startX, endX, value)!, centerY),
        _activePaint,
      );
    }
    final double? emphasisMarker = this.emphasisMarker;
    if (emphasisMarker != null) {
      final double emphasisX = lerpDouble(
        startX,
        endX,
        clampDouble(emphasisMarker, 0, 1),
      )!;
      canvas.drawLine(
        Offset(emphasisX, centerY - _emphasisMarkerHeight / 2),
        Offset(emphasisX, centerY + _emphasisMarkerHeight / 2),
        _emphasisMarkerPaint,
      );
    }
    for (final double marker in markers) {
      final double markerX = lerpDouble(
        startX,
        endX,
        clampDouble(marker, 0, 1),
      )!;
      canvas.drawCircle(Offset(markerX, centerY), _markerRadius, _markerPaint);
    }
  }

  @override
  bool shouldRepaint(_BsScrubberPainter oldDelegate) {
    return oldDelegate.value != value ||
        oldDelegate.emphasisMarker != emphasisMarker ||
        !listEquals(oldDelegate.markers, markers);
  }
}
