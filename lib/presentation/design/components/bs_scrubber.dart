import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import 'bs_glow_pulse.dart';
import 'bs_scrubber_painter.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 재생 위치 스크러버: 탭·수평 드래그 > 0..1 값, 드래그 중 트랙 굵어짐
/// 눈금 3종: 점 눈금(작은 점, onMarkerPressed 있으면 고를 수 있음), 강조 눈금(세로 줄, 고를 수 있음), 암시 눈금(빈 고리, 고를 수 있음)
/// 고를 수 있는 눈금 근처를 누르면 그 눈금 위치로 이동하고 눌린 눈금을 알림
class BsScrubber extends StatefulWidget {
  const BsScrubber({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.markers = const <double>[],
    this.onMarkerPressed,
    this.emphasisMarkers = const <double>[],
    this.emphasisLabels = const <String>[],
    this.selectedEmphasisIndex,
    this.onEmphasisMarkerPressed,
    this.hintMarkers = const <double>[],
    this.selectedHintIndex,
    this.onHintMarkerPressed,
    this.semanticLabel,
    this.height = BsSizes.touchTarget,
  });

  // 현재 위치 (0..1)
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  // 찍은 점 위치 (0..1)
  final List<double> markers;
  // 점 눈금을 누르면 그 번호 알림 (null: 점 눈금은 누를 수 없음)
  final ValueChanged<int>? onMarkerPressed;
  // 강조할 지점들 (0..1, 세로 줄. 예: 타구별 임팩트 시각)과 그중 선택된 것
  final List<double> emphasisMarkers;
  // 강조 눈금 옆에 붙일 번호 (emphasisMarkers와 같은 순서)
  final List<String> emphasisLabels;
  final int? selectedEmphasisIndex;
  final ValueChanged<int>? onEmphasisMarkerPressed;
  // 덜 확실한 지점들 (0..1, 빈 고리. 예: 임팩트 후보)과 그중 선택된 것
  final List<double> hintMarkers;
  final int? selectedHintIndex;
  final ValueChanged<int>? onHintMarkerPressed;
  // null: 재생 위치
  final String? semanticLabel;
  // 터치 영역 높이
  final double height;

  @override
  State<BsScrubber> createState() => _BsScrubberState();
}

class _BsScrubberState extends State<BsScrubber>
    with SingleTickerProviderStateMixin {
  // 접근성 증가·감소 1회 이동량
  static const double _semanticStep = 0.05;
  // 눈금을 누른 것으로 보는 가로 거리 (논리 픽셀)
  static const double _markerPressRadius = 14;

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

  /// 누른 위치에서 가장 가까운 눈금이 반경 안이면 그 눈금으로 이동하고 알림
  bool _tryPressNearestMarker(double localX) {
    final double width = context.size?.width ?? 0;
    if (width <= 0) return false;
    double nearestDistance = _markerPressRadius;
    VoidCallback? pressNearest;
    double nearestValue = 0;
    void consider(List<double> markers, ValueChanged<int>? onMarkerPressed) {
      if (onMarkerPressed == null) return;
      for (final (int markerIndex, double marker) in markers.indexed) {
        final double distance = (marker * width - localX).abs();
        if (distance <= nearestDistance) {
          nearestDistance = distance;
          nearestValue = marker;
          pressNearest = () => onMarkerPressed(markerIndex);
        }
      }
    }

    consider(widget.markers, widget.onMarkerPressed);
    consider(widget.hintMarkers, widget.onHintMarkerPressed);
    consider(widget.emphasisMarkers, widget.onEmphasisMarkerPressed);
    final VoidCallback? pressMarker = pressNearest;
    if (pressMarker == null) return false;
    widget.onChangeStart?.call(nearestValue);
    widget.onChanged(nearestValue);
    widget.onChangeEnd?.call(nearestValue);
    pressMarker();
    return true;
  }

  void _onTapUp(TapUpDetails details) {
    if (_tryPressNearestMarker(details.localPosition.dx)) return;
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
    return PercentLabelFormatter.format(clampDouble(value, 0, 1));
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
      label:
          widget.semanticLabel ??
          AppLocalizations.of(context).editorPlaybackPosition,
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
        child: BsGlowPulse(
          period: BsMotion.markerPulsePeriod,
          isActive:
              widget.selectedEmphasisIndex != null ||
              widget.selectedHintIndex != null,
          builder: (BuildContext context, Animation<double> pulse) {
            // 그림은 height 그대로, 누르는 영역은 최소 터치 크기까지 확보
            return SizedBox(
              height: math.max(widget.height, BsSizes.touchTarget),
              child: Center(
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: Size(double.infinity, widget.height),
                    painter: BsScrubberPainter(
                      value: clampedValue,
                      markers: widget.markers,
                      emphasisMarkers: widget.emphasisMarkers,
                      emphasisLabels: widget.emphasisLabels,
                      selectedEmphasisIndex: widget.selectedEmphasisIndex,
                      hintMarkers: widget.hintMarkers,
                      selectedHintIndex: widget.selectedHintIndex,
                      dragEmphasis: _dragEmphasis,
                      pulse: pulse,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
