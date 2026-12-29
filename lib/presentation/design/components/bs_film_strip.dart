import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import 'bs_film_playhead.dart';
import 'bs_film_reel.dart';
import 'bs_film_strip_painter.dart';
import 'bs_film_zoom.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 필름 줄 (#313): 영상 썸네일을 가로로 이어 붙이고 가운데 재생 위치 선은 고정, 필름을 밀어 위치 이동
/// 탭: 누른 자리 시각으로 이동 (눈금 근처면 그 눈금으로 이동하고 알림), 위 가운데 시각 알약
/// 필름 위: 타구 구간 띠, 타구 요점 점, 후보 고리 (썸네일을 읽기 전에는 빈 칸)
/// isFittedToWidth면 영상 전체를 줄 폭에 맞추고 재생 위치 선이 움직임 (자른 구간이 한눈에)
/// range가 있으면 양 끝 손잡이를 끌어 구간 조절 (잡은 동안 필름 고정, 멈추면 확대), keptRange 밖은 어둡게
class BsFilmStrip extends StatefulWidget {
  const BsFilmStrip({
    super.key,
    required this.progress,
    required this.onChanged,
    required this.cellCount,
    required this.timeLabel,
    this.thumbnails = const <Uint8List>[],
    this.bands = const <(double, double)>[],
    this.markers = const <double>[],
    this.onMarkerPressed,
    this.hintMarkers = const <double>[],
    this.selectedHintIndex,
    this.onHintMarkerPressed,
    this.range,
    this.keptRange,
    this.onRangeDragStart,
    this.onRangeDragged,
    this.onRangeDragEnd,
    this.isFittedToWidth = false,
    this.semanticLabel,
    this.cellEdges,
  });

  // 현재 위치 (0..1)
  final double progress;
  final ValueChanged<double> onChanged;
  // 칸 경계 (0..1), null: 같은 폭
  final List<double>? cellEdges;
  // 필름 칸 수 (필름 길이 = 칸 수 x 칸 폭), 썸네일은 칸 순서대로 (모자라면 빈 칸)
  final int cellCount;
  final List<Uint8List> thumbnails;
  // 재생 위치 선 위 시각 알약 문구
  final String timeLabel;
  // 타구 구간 (0..1 시작·끝)
  final List<(double, double)> bands;
  // 타구 요점 (0..1), 누르면 그 번호 알림
  final List<double> markers;
  final ValueChanged<int>? onMarkerPressed;
  // 후보 (0..1 빈 고리)와 그중 선택된 것
  final List<double> hintMarkers;
  final int? selectedHintIndex;
  final ValueChanged<int>? onHintMarkerPressed;
  // 조절 구간 (0..1 시작·끝, null: 손잡이 없음)
  final (double, double)? range;
  // 자르기로 남기는 구간 (0..1 시작·끝, null: 전체), 밖은 어둡게 덮음
  final (double, double)? keptRange;
  final VoidCallback? onRangeDragStart;
  // 손잡이를 끄는 중: 끄는 쪽이 시작인지, 그 자리 (0..1)
  final void Function(bool isStart, double progress)? onRangeDragged;
  final void Function(bool isStart)? onRangeDragEnd;
  // null: 재생 위치
  final String? semanticLabel;
  // true: 필름 전체를 줄 폭에 맞춤 (바뀌면 미끄러지며 전환)
  final bool isFittedToWidth;

  @override
  State<BsFilmStrip> createState() => _BsFilmStripState();
}

class _BsFilmStripState extends State<BsFilmStrip>
    with TickerProviderStateMixin {
  // 접근성 증가·감소 1회 이동량
  static const double _semanticStep = 0.05;
  // 눈금을 누른 것으로 보는 가로 거리 (논리 픽셀)
  static const double _markerPressRadius = 14;
  // 필름 위 끝 (위 가운데 시각 알약 아래 일부가 필름과 겹침)
  static const double _filmTopInset = 12;
  // 폭에 맞춘 필름의 좌우 여백
  static const double _fittedInset = BsSpacing.sm;

  late final BsFilmHandleGrab _grab = BsFilmHandleGrab(
    tickerProvider: this,
    onChanged: () => setState(() {}),
  );
  // 손잡이를 실제로 옮겼는지 (옮긴 때만 시작·끝을 알림)
  bool _isRangeDragStarted = false;

  double get _filmWidth =>
      math.max(1, widget.cellCount) * BsSizes.filmCellWidth;

  @override
  void dispose() {
    _grab.dispose();
    super.dispose();
  }

  /// 손잡이 자리를 눌렀으면 잡음
  void _onPointerDown(double localX, BsFilmViewport viewport) {
    final bool? isStart = _isStartHandleAt(localX, viewport);
    final (double, double)? range = widget.range;
    if (isStart == null || range == null) return;
    _grab.grab(
      isStart: isStart,
      pointerX: localX,
      handleProgress: isStart ? range.$1 : range.$2,
      viewport: viewport,
    );
  }

  void _onPointerReleased() {
    final bool? isStart = _grab.isStart;
    _grab.release();
    if (isStart == null || !_isRangeDragStarted) return;
    _isRangeDragStarted = false;
    widget.onRangeDragEnd?.call(isStart);
  }

  /// 평소(재생 위치가 가운데) 자리 > 폭에 맞춘 자리 사이, fitAmount 0..1
  BsFilmViewport _toRestingViewport(double stripWidth, double fitAmount) {
    final double centeredLeft =
        stripWidth / 2 - clampDouble(widget.progress, 0, 1) * _filmWidth;
    return (
      left: lerpDouble(centeredLeft, _fittedInset, fitAmount)!,
      width: lerpDouble(_filmWidth, stripWidth - _fittedInset * 2, fitAmount)!,
    );
  }

  /// 줄 안 가로 위치 > 0..1 값
  double _toValue(double localX, BsFilmViewport viewport) =>
      clampDouble((localX - viewport.left) / viewport.width, 0, 1);

  /// 누른 자리에서 가장 가까운 눈금이 반경 안이면 그 눈금으로 이동하고 알림
  bool _tryPressNearestMarker(double localX, BsFilmViewport viewport) {
    double nearestDistance = _markerPressRadius;
    VoidCallback? pressNearest;
    void consider(List<double> markers, ValueChanged<int>? onPressed) {
      if (onPressed == null) return;
      for (final (int markerIndex, double marker) in markers.indexed) {
        final double markerX = viewport.left + marker * viewport.width;
        final double distance = (markerX - localX).abs();
        if (distance <= nearestDistance) {
          nearestDistance = distance;
          // 타구 먼저 고름: 자동 자르기 구간이 따라간 뒤에 그 시각으로 이동
          pressNearest = () {
            onPressed(markerIndex);
            widget.onChanged(marker);
          };
        }
      }
    }

    consider(widget.markers, widget.onMarkerPressed);
    consider(widget.hintMarkers, widget.onHintMarkerPressed);
    final VoidCallback? pressMarker = pressNearest;
    if (pressMarker == null) return false;
    pressMarker();
    return true;
  }

  /// 누른 자리의 구간 손잡이가 시작 쪽인지 (손잡이 반경 밖이면 null)
  bool? _isStartHandleAt(double localX, BsFilmViewport viewport) {
    final (double, double)? range = widget.range;
    if (range == null) return null;
    double toDistance(double progress) =>
        (viewport.left + progress * viewport.width - localX).abs();
    final double startDistance = toDistance(range.$1);
    final double endDistance = toDistance(range.$2);
    if (math.min(startDistance, endDistance) > BsSizes.touchTarget / 2) {
      return null;
    }
    return startDistance <= endDistance;
  }

  /// 손잡이를 잡았으면 구간 조절, 아니면 필름을 민 만큼 반대로 이동 (손가락을 따라 필름이 움직임)
  /// 폭에 맞춘 필름은 고정이라 손가락 자리로 이동
  void _onDragUpdate(DragUpdateDetails details, BsFilmViewport viewport) {
    if (_grab.isStart case final bool isStart) {
      if (!_isRangeDragStarted) {
        _isRangeDragStarted = true;
        widget.onRangeDragStart?.call();
      }
      widget.onRangeDragged?.call(
        isStart,
        _grab.moveTo(details.localPosition.dx, details.delta.dx),
      );
      return;
    }
    widget.onChanged(
      widget.isFittedToWidth
          ? _toValue(details.localPosition.dx, viewport)
          : clampDouble(widget.progress, 0, 1) - details.delta.dx / _filmWidth,
    );
  }

  void _stepBy(double delta) =>
      widget.onChanged(clampDouble(widget.progress + delta, 0, 1));

  String _toPercentLabel(double progress) =>
      PercentLabelFormatter.format(clampDouble(progress, 0, 1));

  @override
  Widget build(BuildContext context) {
    final double clampedProgress = clampDouble(widget.progress, 0, 1);
    return Semantics(
      container: true,
      slider: true,
      label:
          widget.semanticLabel ??
          AppLocalizations.of(context).editorPlaybackPosition,
      value: _toPercentLabel(clampedProgress),
      increasedValue: _toPercentLabel(clampedProgress + _semanticStep),
      decreasedValue: _toPercentLabel(clampedProgress - _semanticStep),
      onIncrease: () => _stepBy(_semanticStep),
      onDecrease: () => _stepBy(-_semanticStep),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: widget.isFittedToWidth ? 1 : 0),
        duration: BsMotion.resolve(context, BsMotion.slow),
        curve: BsMotion.curve,
        builder: (BuildContext context, double fitAmount, _) => LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) =>
              _buildGestureArea(
                constraints.maxWidth,
                fitAmount,
                clampedProgress,
              ),
        ),
      ),
    );
  }

  /// 손잡이는 누른 순간 잡음 (움직이지 않고 오래 눌러도 확대)
  Widget _buildGestureArea(
    double stripWidth,
    double fitAmount,
    double clampedProgress,
  ) {
    final BsFilmViewport viewport = _grab.resolve(
      _toRestingViewport(stripWidth, fitAmount),
    );
    return Listener(
      onPointerDown: (PointerDownEvent event) =>
          _onPointerDown(event.localPosition.dx, viewport),
      onPointerUp: (_) => _onPointerReleased(),
      onPointerCancel: (_) => _onPointerReleased(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (TapUpDetails details) {
          if (_grab.hasZoomed ||
              _tryPressNearestMarker(details.localPosition.dx, viewport)) {
            return;
          }
          widget.onChanged(_toValue(details.localPosition.dx, viewport));
        },
        onHorizontalDragUpdate: (DragUpdateDetails details) =>
            _onDragUpdate(details, viewport),
        child: _buildTrack(viewport, stripWidth, clampedProgress),
      ),
    );
  }

  /// 누름 영역 높이의 줄: 필름 > 재생 위치 선 > 시각 알약
  Widget _buildTrack(
    BsFilmViewport viewport,
    double stripWidth,
    double clampedProgress,
  ) {
    final double playheadX = viewport.left + clampedProgress * viewport.width;
    return SizedBox(
      height: BsSizes.touchTarget,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned(
            left: 0,
            right: 0,
            top: _filmTopInset,
            height: _grab.filmHeight,
            child: BsFilmReel(
              viewport: viewport,
              height: _grab.filmHeight,
              cellCount: widget.cellCount,
              cellEdges: widget.cellEdges,
              thumbnails: widget.thumbnails,
              painter: BsFilmStripPainter(
                bands: widget.bands,
                markers: widget.markers,
                hintMarkers: widget.hintMarkers,
                selectedHintIndex: widget.selectedHintIndex,
                range: widget.range,
                keptRange: widget.keptRange,
              ),
            ),
          ),
          BsFilmPlayhead(
            left: playheadX - BsSizes.filmPlayheadWidth / 2,
            top: _filmTopInset - BsSpacing.xs,
          ),
          BsFilmTimeLabel(
            label: widget.timeLabel,
            alignmentX: clampDouble(playheadX / stripWidth * 2 - 1, -1, 1),
          ),
        ],
      ),
    );
  }
}
