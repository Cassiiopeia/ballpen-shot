import 'dart:math' as math;

/// 추론 상자: 화소 범위 [left, right) x [top, bottom)
typedef HeatmapInferenceBox = ({int left, int top, int right, int bottom});

/// 추론 1회 계획: 상자, 그 상자에서 잘라 저장할 타일 (행, 열)
typedef HeatmapInferencePlan = ({
  HeatmapInferenceBox box,
  List<(int, int)> tiles,
});

/// 빠진 타일 > 추론 상자 계획: 타일 외곽 + 여유 > 64 단위 상자, 화소 상한을 넘으면 타일 행 묶음(한 행도 넘으면 열 묶음)으로 나눔 (#205)
/// 상자마다 여유 40px(모델 문맥 32 + 8)를 두므로 나눠 추론해도 타일 값은 한 상자 추론과 같음
class HeatmapInferencePlanner {
  const HeatmapInferencePlanner({required this.width, required this.height});

  // 타일 한 변 (px, 8 배수, m5_flight2.TILE_CORE_PIXELS)
  static const int tileSize = 256;
  // 타일 계산 여유 (px, 8 배수, flight2_cost 문맥 32 + 8)
  static const int haloPixels = 40;
  // 추론 상자 크기 단위 (px, 입력 모양 종류 줄이기)
  static const int shapeUnit = 64;
  // 추론 상자 1개 최대 화소 (640x896: 씨앗 탐색 상자 1600x896 > 타일 2행씩 3번)
  // ORT 메모리 영역은 가장 큰 입력 모양만큼 커지고 줄지 않아 상한으로 최고치를 묶음 (#205)
  static const int maximumInferencePixels = 640 * 896;

  // 영역 크기 (8 배수 내림, px)
  final int width;
  final int height;

  /// 빠진 타일 > 추론 계획 (상한 안이면 1회, 넘으면 타일 행 오름차순 묶음 > 열 오름차순 묶음)
  List<HeatmapInferencePlan> plan(List<(int, int)> missingTiles) {
    if (_isWithinLimit(missingTiles)) {
      return <HeatmapInferencePlan>[_toPlan(missingTiles)];
    }
    final List<HeatmapInferencePlan> plans = <HeatmapInferencePlan>[];
    for (final List<(int, int)> band in _groupWithinLimit(
      missingTiles,
      ((int, int) tile) => tile.$1,
    )) {
      if (_isWithinLimit(band)) {
        plans.add(_toPlan(band));
        continue;
      }
      // 한 행도 상한을 넘는 넓은 영역: 그 행을 열 묶음으로
      for (final List<(int, int)> part in _groupWithinLimit(
        band,
        ((int, int) tile) => tile.$2,
      )) {
        plans.add(_toPlan(part));
      }
    }
    return plans;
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

  HeatmapInferencePlan _toPlan(List<(int, int)> tiles) =>
      (box: boxOf(tiles), tiles: tiles);

  bool _isWithinLimit(List<(int, int)> tiles) {
    final HeatmapInferenceBox box = boxOf(tiles);
    return (box.right - box.left) * (box.bottom - box.top) <=
        maximumInferencePixels;
  }

  /// 기준(행 또는 열) 오름차순으로 같은 기준 타일을 이어 붙이다 상한을 넘기 직전에 끊음 (한 기준 값은 나누지 않음)
  List<List<(int, int)>> _groupWithinLimit(
    List<(int, int)> tiles,
    int Function((int, int) tile) keyOf,
  ) {
    final List<int> keys = tiles.map(keyOf).toSet().toList()..sort();
    final List<List<(int, int)>> groups = <List<(int, int)>>[];
    List<(int, int)> current = <(int, int)>[];
    for (final int key in keys) {
      final List<(int, int)> keyTiles = <(int, int)>[
        for (final (int, int) tile in tiles)
          if (keyOf(tile) == key) tile,
      ];
      final List<(int, int)> extended = <(int, int)>[...current, ...keyTiles];
      if (current.isNotEmpty && !_isWithinLimit(extended)) {
        groups.add(current);
        current = keyTiles;
      } else {
        current = extended;
      }
    }
    if (current.isNotEmpty) groups.add(current);
    return groups;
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
