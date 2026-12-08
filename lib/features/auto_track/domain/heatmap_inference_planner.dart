import 'dart:math' as math;

/// 추론 상자: 화소 범위 [left, right) x [top, bottom)
typedef HeatmapInferenceBox = ({int left, int top, int right, int bottom});

/// 추론 1회 계획: 상자, 그 상자에서 잘라 저장할 타일 (행, 열)
typedef HeatmapInferencePlan = ({
  HeatmapInferenceBox box,
  List<(int, int)> tiles,
});

/// 빠진 타일 > 추론 상자 계획: 첫 빠진 타일 기준 3행 x 3열 묶음 > 묶음마다 타일 외곽 + 여유 > 64 단위 상자 (최대 640x640, #205)
/// 상자마다 여유 40px(모델 문맥 32 + 8)를 두므로 나눠 추론해도 타일 값은 한 상자 추론과 같음
class HeatmapInferencePlanner {
  const HeatmapInferencePlanner({required this.width, required this.height});

  // 타일 한 변 (px, 8 배수): 튜닝 영상 10개 비행 추론 화소가 가장 적은 크기 (256 대비 -12%, #320)
  static const int tileSize = 160;
  // 타일 계산 여유 (px, 8 배수, flight2_cost 문맥 32 + 8)
  static const int haloPixels = 40;
  // 추론 상자 크기 단위 (px, 입력 모양 종류 줄이기)
  static const int shapeUnit = 64;
  // 추론 상자 한 변 상한 (px): ORT 메모리 영역은 가장 큰 입력 모양만큼 커지고 줄지 않아 연장 단계 수준에 묶음 (#205, 640x896 보다 최고치 130~350MB 낮음)
  static const int maximumBoxSide = 640;
  // 추론 1회 타일 묶음 상한: 타일 외곽 + 여유 x 2 가 상한 안 (160px 타일 3행 x 3열 > 560 > 576x576, 씨앗 탐색 상자 약 1600x896 을 나눔)
  static const int maximumTileRowsPerInference =
      (maximumBoxSide - 2 * haloPixels) ~/ tileSize;
  static const int maximumTileColumnsPerInference =
      maximumTileRowsPerInference;

  // 영역 크기 (8 배수 내림, px)
  final int width;
  final int height;

  /// 빠진 타일 > 추론 계획 (가장 위·왼쪽 빠진 타일 기준 칸으로 묶음, 첫 타일 순서 유지)
  List<HeatmapInferencePlan> plan(List<(int, int)> missingTiles) {
    if (missingTiles.isEmpty) return const <HeatmapInferencePlan>[];
    final int firstRow = missingTiles
        .map(((int, int) tile) => tile.$1)
        .reduce(math.min);
    final int firstColumn = missingTiles
        .map(((int, int) tile) => tile.$2)
        .reduce(math.min);
    final Map<(int, int), List<(int, int)>> tilesByBlock =
        <(int, int), List<(int, int)>>{};
    for (final (int row, int column) in missingTiles) {
      tilesByBlock
          .putIfAbsent((
            (row - firstRow) ~/ maximumTileRowsPerInference,
            (column - firstColumn) ~/ maximumTileColumnsPerInference,
          ), () => <(int, int)>[])
          .add((row, column));
    }
    return <HeatmapInferencePlan>[
      for (final List<(int, int)> tiles in tilesByBlock.values)
        (box: boxOf(tiles), tiles: tiles),
    ];
  }

  /// 타일 외곽 + 여유 > 영역 안 64 단위 추론 상자
  HeatmapInferenceBox boxOf(List<(int, int)> tiles) {
    final Iterable<int> rows = tiles.map(((int, int) tile) => tile.$1);
    final Iterable<int> columns = tiles.map(((int, int) tile) => tile.$2);
    final (int, int) rowRange = _quantizeSpan(
      rows.reduce(math.min) * tileSize - haloPixels,
      (rows.reduce(math.max) + 1) * tileSize + haloPixels,
      height,
    );
    final (int, int) columnRange = _quantizeSpan(
      columns.reduce(math.min) * tileSize - haloPixels,
      (columns.reduce(math.max) + 1) * tileSize + haloPixels,
      width,
    );
    return (
      left: columnRange.$1,
      top: rowRange.$1,
      right: columnRange.$2,
      bottom: rowRange.$2,
    );
  }

  /// [start, stop) > limit 안 shapeUnit 배수 길이 (시작 8 배수 유지, 경계에서는 안쪽으로 밀기)
  static (int, int) _quantizeSpan(int start, int stop, int limit) {
    final int clippedStart = math.max(0, start);
    final int clippedStop = math.min(limit, stop);
    final int length = math.min(
      limit,
      (clippedStop - clippedStart + shapeUnit - 1) ~/ shapeUnit * shapeUnit,
    );
    final int shiftedStart = math.max(
      0,
      math.min(clippedStart, limit - length),
    );
    return (shiftedStart, shiftedStart + length);
  }
}
