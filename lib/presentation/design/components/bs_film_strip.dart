import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_film_strip_painter.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';

/// 필름 줄 (#313): 영상 썸네일을 가로로 이어 붙이고 가운데 재생 위치 선은 고정, 필름을 밀어 위치 이동
/// 탭: 누른 자리 시각으로 이동 (눈금 근처면 그 눈금으로 이동하고 알림), 위 가운데 시각 알약
/// 필름 위: 타구 구간 띠, 타구 요점 점, 후보 고리 (썸네일을 읽기 전에는 빈 칸)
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
    this.semanticLabel = '재생 위치',
  });

  // 현재 위치 (0..1)
  final double progress;
  final ValueChanged<double> onChanged;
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
  final String semanticLabel;

  @override
  State<BsFilmStrip> createState() => _BsFilmStripState();
}

class _BsFilmStripState extends State<BsFilmStrip> {
  // 접근성 증가·감소 1회 이동량
  static const double _semanticStep = 0.05;
  // 눈금을 누른 것으로 보는 가로 거리 (논리 픽셀)
  static const double _markerPressRadius = 14;
  // 필름 위 끝 (위 가운데 시각 알약 아래 일부가 필름과 겹침)
  static const double _filmTopInset = 12;

  double get _filmWidth =>
      math.max(1, widget.cellCount) * BsSizes.filmCellWidth;

  /// 줄 안 가로 위치 > 0..1 값 (가운데 선 = 현재 위치)
  double _toValue(double localX, double stripWidth) =>
      clampDouble(widget.progress + (localX - stripWidth / 2) / _filmWidth, 0, 1);

  /// 누른 자리에서 가장 가까운 눈금이 반경 안이면 그 눈금으로 이동하고 알림
  bool _tryPressNearestMarker(double localX, double stripWidth) {
    double nearestDistance = _markerPressRadius;
    VoidCallback? pressNearest;
    void consider(List<double> markers, ValueChanged<int>? onPressed) {
      if (onPressed == null) return;
      for (final (int markerIndex, double marker) in markers.indexed) {
        final double markerX =
            stripWidth / 2 + (marker - widget.progress) * _filmWidth;
        final double distance = (markerX - localX).abs();
        if (distance <= nearestDistance) {
          nearestDistance = distance;
          pressNearest = () {
            widget.onChanged(marker);
            onPressed(markerIndex);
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
      label: widget.semanticLabel,
      value: _toPercentLabel(clampedProgress),
      increasedValue: _toPercentLabel(clampedProgress + _semanticStep),
      decreasedValue: _toPercentLabel(clampedProgress - _semanticStep),
      onIncrease: () => _stepBy(_semanticStep),
      onDecrease: () => _stepBy(-_semanticStep),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double stripWidth = constraints.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (TapUpDetails details) {
              if (_tryPressNearestMarker(
                details.localPosition.dx,
                stripWidth,
              )) {
                return;
              }
              widget.onChanged(_toValue(details.localPosition.dx, stripWidth));
            },
            // 필름을 민 만큼 반대로 이동 (손가락을 따라 필름이 움직임)
            onHorizontalDragUpdate: (DragUpdateDetails details) =>
                widget.onChanged(clampedProgress - details.delta.dx / _filmWidth),
            child: SizedBox(
              height: BsSizes.touchTarget,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Positioned(
                    left: 0,
                    right: 0,
                    top: _filmTopInset,
                    height: BsSizes.filmHeight,
                    child: _buildFilm(stripWidth, clampedProgress),
                  ),
                  _buildPlayhead(stripWidth),
                  _buildTimeLabel(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 필름: 둥근 모서리 창 안에서 현재 위치가 가운데 선에 오도록 옮김
  Widget _buildFilm(double stripWidth, double clampedProgress) {
    final double filmLeft = stripWidth / 2 - clampedProgress * _filmWidth;
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.sm / 2),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: <Widget>[
          Positioned(
            left: filmLeft,
            top: 0,
            width: _filmWidth,
            height: BsSizes.filmHeight,
            child: RepaintBoundary(
              child: Stack(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      for (
                        int cellIndex = 0;
                        cellIndex < math.max(1, widget.cellCount);
                        cellIndex++
                      )
                        _buildCell(cellIndex),
                    ],
                  ),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: BsFilmStripPainter(
                        bands: widget.bands,
                        markers: widget.markers,
                        hintMarkers: widget.hintMarkers,
                        selectedHintIndex: widget.selectedHintIndex,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 칸 하나: 썸네일(읽기 전에는 빈 칸) + 오른쪽 경계선
  Widget _buildCell(int cellIndex) {
    final Uint8List? thumbnail = cellIndex < widget.thumbnails.length
        ? widget.thumbnails[cellIndex]
        : null;
    return Container(
      width: BsSizes.filmCellWidth,
      height: BsSizes.filmHeight,
      decoration: const BoxDecoration(
        color: BsColors.filmCellPlaceholder,
        border: Border(
          right: BorderSide(
            color: BsColors.filmCellDivider,
            width: BsSizes.borderWidth,
          ),
        ),
      ),
      child: thumbnail == null
          ? null
          : Image.memory(
              thumbnail,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            ),
    );
  }

  /// 가운데 고정 재생 위치 선 (필름 위아래로 조금 넘침)
  Widget _buildPlayhead(double stripWidth) {
    return Positioned(
      left: stripWidth / 2 - BsSizes.filmPlayheadWidth / 2,
      top: _filmTopInset - BsSpacing.xs,
      width: BsSizes.filmPlayheadWidth,
      height: BsSizes.filmHeight + BsSpacing.sm,
      child: const DecoratedBox(
        decoration: BoxDecoration(
          color: BsColors.accent,
          borderRadius: BorderRadius.all(Radius.circular(BsRadius.pill)),
        ),
      ),
    );
  }

  /// 재생 위치 선 위 시각 알약
  Widget _buildTimeLabel() {
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: Center(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: BsColors.accent,
            borderRadius: BorderRadius.all(Radius.circular(BsRadius.pill)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
            child: Text(
              widget.timeLabel,
              maxLines: 1,
              style: BsTypography.caption.copyWith(
                color: BsColors.onAccent,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
