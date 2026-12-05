import 'dart:math' as math;
import 'dart:typed_data';

import 'ball_flight_tracker.dart';
import 'heatmap_inference_planner.dart';
import 'heatmap_plane.dart';

/// 비행 추적용 히트맵: 프레임마다 256px 타일 단위로 필요한 곳만 추론해 드문드문 저장 (원본 m5_flight_tiles.TiledPeaks, 크기는 m5_flight2 tile256)
/// 빠진 타일 외곽 + 여유 40px 상자 추론(2행 x 2열 타일 묶음마다, 최대 640x640) > 빠진 타일만 복사 (상자 봉우리 = 영역 전체 추론 봉우리)
class TiledHeatmapCanvas implements FlightPeakSource {
  TiledHeatmapCanvas({
    required int regionWidth,
    required int regionHeight,
    required List<int> frameNumbers,
    required this.inferBox,
  }) : width = regionWidth ~/ strideUnit * strideUnit,
       height = regionHeight ~/ strideUnit * strideUnit,
       _positionByFrame = <int, int>{
         for (int position = 0; position < frameNumbers.length; position++)
           frameNumbers[position]: position,
       } {
    _planner = HeatmapInferencePlanner(width: width, height: height);
  }

  static const int tileSize = HeatmapInferencePlanner.tileSize;
  // 모델 전체 보폭 (영역 크기를 이 배수로 내림)
  static const int strideUnit = 8;
  // 봉우리 판정 7x7 창 반경 (px)
  static const int peakRadius = 3;
  // 봉우리 최소 확률 (float32 비교, 원본 flight_infer.PEAK_FLOOR 0.03)
  static final double peakFloor = Float32List.fromList(<double>[0.03])[0];

  /// 추론 상자 (frame, 위, 왼쪽, 높이, 너비) > 히트맵 (높이 x 너비, 행 우선)
  final Future<Float32List> Function(
    int frame,
    int top,
    int left,
    int height,
    int width,
  )
  inferBox;
  // 영역 크기 (8 배수 내림, px)
  final int width;
  final int height;
  late final HeatmapInferencePlanner _planner;
  // 타일 열 수 (마지막 열은 일부만 영역 안)
  int get columnCount => (width + tileSize - 1) ~/ tileSize;
  // 프레임 번호 > 영상 안 순번 (앞뒤 프레임 필요: 첫·끝 순번은 추론 불가)
  final Map<int, int> _positionByFrame;
  // 프레임 > (타일 순번 = 행 x 열 수 + 열) > 타일 (한 변 tileSize)
  final Map<int, Map<int, Float32List>> _tilesByFrame =
      <int, Map<int, Float32List>>{};

  // 비용 통계: 추론 호출 수, 추론 화소 수 (여유·모양 단위 포함)
  int inferenceCallCount = 0;
  int computedPixelCount = 0;

  /// 상자 안 봉우리: 정수 화소 범위 > 타일 확보 > 7x7 국소 최대 > 확률 내림차순 (동률은 행 우선)
  @override
  Future<List<HeatmapPeak>?> findPeaksInBox(
    int frame,
    double left,
    double top,
    double right,
    double bottom,
  ) async {
    final int? position = _positionByFrame[frame];
    if (position == null ||
        position == 0 ||
        position >= _positionByFrame.length - 1) {
      return null;
    }
    // 상자 안 정수 화소 범위 (양 끝 포함)
    final int boxLeft = math.max(0, left.ceil());
    final int boxTop = math.max(0, top.ceil());
    final int boxRight = math.min(width - 1, right.floor());
    final int boxBottom = math.min(height - 1, bottom.floor());
    if (boxRight < boxLeft || boxBottom < boxTop) return const <HeatmapPeak>[];
    // 봉우리 판정에 상자 바깥 3px 까지 (영역 경계에서 자름 = 가장자리 복제 최대와 같음)
    final _PixelSpan part = (
      left: math.max(0, boxLeft - peakRadius),
      top: math.max(0, boxTop - peakRadius),
      right: math.min(width, boxRight + 1 + peakRadius),
      bottom: math.min(height, boxBottom + 1 + peakRadius),
    );
    await _ensureTiles(frame, part);
    final Float32List partValues = _copyPart(frame, part);
    final Float32List localMaximums = _computeLocalMaximums(
      partValues,
      part.right - part.left,
      part.bottom - part.top,
    );
    return _collectPeaks(partValues, localMaximums, part, (
      left: boxLeft,
      top: boxTop,
      right: boxRight + 1,
      bottom: boxBottom + 1,
    ));
  }

  /// 앞 프레임 타일 정리: frame - 1 보다 앞이고 keepThroughFrame 보다 뒤인 프레임
  @override
  void onForwardFrameReached(int frame, {required int keepThroughFrame}) {
    _tilesByFrame.removeWhere(
      (int storedFrame, Map<int, Float32List> tiles) =>
          storedFrame < frame - 1 && storedFrame > keepThroughFrame,
    );
  }

  /// 범위를 덮는 빠진 타일 계산: 추론 계획(2x2 타일 묶음, #205) > 계획마다 1회 추론 > 빠진 타일만 저장
  Future<void> _ensureTiles(int frame, _PixelSpan span) async {
    final List<(int, int)> missingTiles = _findMissingTiles(frame, span);
    if (missingTiles.isEmpty) return;
    for (final HeatmapInferencePlan plan in _planner.plan(missingTiles)) {
      await _inferTiles(frame, plan.box, plan.tiles);
    }
  }

  /// 상자 1회 추론 > 계획 타일 잘라 저장
  Future<void> _inferTiles(
    int frame,
    _PixelSpan inferred,
    List<(int, int)> tilesToStore,
  ) async {
    final int inferredWidth = inferred.right - inferred.left;
    final int inferredHeight = inferred.bottom - inferred.top;
    final Float32List heatmap = await inferBox(
      frame,
      inferred.top,
      inferred.left,
      inferredHeight,
      inferredWidth,
    );
    if (heatmap.length != inferredWidth * inferredHeight) {
      throw StateError(
        'inferBox returned ${heatmap.length} values, expected ${inferredWidth * inferredHeight}',
      );
    }
    inferenceCallCount++;
    computedPixelCount += inferredWidth * inferredHeight;
    final Map<int, Float32List> tiles = _tilesByFrame.putIfAbsent(
      frame,
      () => <int, Float32List>{},
    );
    for (final (int row, int column) in tilesToStore) {
      tiles[row * columnCount + column] = _cutTile(
        heatmap,
        inferred,
        row,
        column,
      );
    }
  }

  /// 범위를 덮는 타일 중 저장 안 된 (행, 열)
  List<(int, int)> _findMissingTiles(int frame, _PixelSpan span) {
    final Map<int, Float32List> storedTiles =
        _tilesByFrame[frame] ?? const <int, Float32List>{};
    return <(int, int)>[
      for (
        int row = span.top ~/ tileSize;
        row <= (span.bottom - 1) ~/ tileSize;
        row++
      )
        for (
          int column = span.left ~/ tileSize;
          column <= (span.right - 1) ~/ tileSize;
          column++
        )
          if (!storedTiles.containsKey(row * columnCount + column))
            (row, column),
    ];
  }

  /// 추론 히트맵 > 타일 1개 (영역 밖 칸은 0)
  Float32List _cutTile(
    Float32List heatmap,
    _PixelSpan inferred,
    int row,
    int column,
  ) {
    final Float32List tile = Float32List(tileSize * tileSize);
    final int tileTop = row * tileSize;
    final int tileLeft = column * tileSize;
    final int tileBottom = math.min(height, tileTop + tileSize);
    final int tileRight = math.min(width, tileLeft + tileSize);
    final int inferredWidth = inferred.right - inferred.left;
    for (int y = tileTop; y < tileBottom; y++) {
      final int sourceStart =
          (y - inferred.top) * inferredWidth + (tileLeft - inferred.left);
      tile.setRange(
        (y - tileTop) * tileSize,
        (y - tileTop) * tileSize + tileRight - tileLeft,
        heatmap,
        sourceStart,
      );
    }
    return tile;
  }

  /// 저장 타일 > 범위 화소 (행 우선, 타일 경계마다 이어 붙임)
  Float32List _copyPart(int frame, _PixelSpan span) {
    final Map<int, Float32List> tiles = _tilesByFrame[frame]!;
    final int partWidth = span.right - span.left;
    final Float32List part = Float32List(partWidth * (span.bottom - span.top));
    for (int y = span.top; y < span.bottom; y++) {
      final int row = y ~/ tileSize;
      final int rowStart = (y - span.top) * partWidth - span.left;
      int x = span.left;
      while (x < span.right) {
        final int column = x ~/ tileSize;
        final int runEnd = math.min(span.right, (column + 1) * tileSize);
        final int tileOffset =
            (y - row * tileSize) * tileSize + x - column * tileSize;
        part.setRange(
          rowStart + x,
          rowStart + runEnd,
          tiles[row * columnCount + column]!,
          tileOffset,
        );
        x = runEnd;
      }
    }
    return part;
  }

  /// 7x7 국소 최대 (가로 > 세로 분리, 범위 밖은 제외)
  static Float32List _computeLocalMaximums(
    Float32List part,
    int partWidth,
    int partHeight,
  ) {
    final Float32List horizontal = Float32List(part.length);
    for (int y = 0; y < partHeight; y++) {
      for (int x = 0; x < partWidth; x++) {
        double maximum = part[y * partWidth + x];
        for (
          int near = math.max(0, x - peakRadius);
          near <= math.min(partWidth - 1, x + peakRadius);
          near++
        ) {
          maximum = math.max(maximum, part[y * partWidth + near]);
        }
        horizontal[y * partWidth + x] = maximum;
      }
    }
    final Float32List both = Float32List(part.length);
    for (int y = 0; y < partHeight; y++) {
      for (int x = 0; x < partWidth; x++) {
        double maximum = horizontal[y * partWidth + x];
        for (
          int near = math.max(0, y - peakRadius);
          near <= math.min(partHeight - 1, y + peakRadius);
          near++
        ) {
          maximum = math.max(maximum, horizontal[near * partWidth + x]);
        }
        both[y * partWidth + x] = maximum;
      }
    }
    return both;
  }

  /// 상자 안 봉우리 (국소 최대와 같고 바닥 이상) > 확률 내림차순, 동률은 행 우선
  static List<HeatmapPeak> _collectPeaks(
    Float32List part,
    Float32List localMaximums,
    _PixelSpan partSpan,
    _PixelSpan box,
  ) {
    final int partWidth = partSpan.right - partSpan.left;
    final List<HeatmapPeak> peaks = <HeatmapPeak>[];
    for (int y = box.top; y < box.bottom; y++) {
      for (int x = box.left; x < box.right; x++) {
        final int index = (y - partSpan.top) * partWidth + x - partSpan.left;
        final double probability = part[index];
        if (probability >= peakFloor && probability == localMaximums[index]) {
          peaks.add(
            HeatmapPeak(
              x: x.toDouble(),
              y: y.toDouble(),
              probability: probability,
            ),
          );
        }
      }
    }
    peaks.sort((HeatmapPeak first, HeatmapPeak second) {
      final int byProbability = second.probability.compareTo(first.probability);
      if (byProbability != 0) return byProbability;
      final int byRow = first.y.compareTo(second.y);
      return byRow != 0 ? byRow : first.x.compareTo(second.x);
    });
    return peaks;
  }
}

/// 화소 범위 [left, right) x [top, bottom)
typedef _PixelSpan = ({int left, int top, int right, int bottom});
