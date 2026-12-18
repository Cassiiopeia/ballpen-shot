import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/flight_heatmap_tile_cache.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_inference_planner.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/tiled_heatmap_canvas.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

// 세로 영상 비행 상자 크기 (1080x1920 화면, 정지 공 아래쪽 > 상자 거의 1080x1700, 8 배수)
const int _regionWidth = 1080;
const int _regionHeight = 1696;
// 씨앗 탐색 상자 (정지 공 기준 가로 500 x 세로 1140)
const List<double> _seedSearchBox = <double>[300, 380, 800, 1520];
const List<int> _frames = <int>[5, 6, 7];

/// 위치만으로 정해지는 합성 히트맵 값 (어느 상자로 추론해도 같은 화소 = 같은 값)
double _heatAt(int x, int y) {
  final int hash = (x * 7919 + y * 104729 + ((x * y) % 1009) * 31) % 4093;
  return hash % 5 == 0 ? ((hash * 37) % 256) / 256 : 0;
}

/// 추론 흉내: 상자 기록 + 위치 값
class _PositionHeatmap {
  final List<(int, int, int, int)> requestedBoxes = <(int, int, int, int)>[];

  Future<Float32List> inferBox(
    int frame,
    int top,
    int left,
    int height,
    int width,
  ) async {
    requestedBoxes.add((top, left, height, width));
    return Float32List.fromList(<double>[
      for (int y = top; y < top + height; y++)
        for (int x = left; x < left + width; x++) _heatAt(x, y),
    ]);
  }
}

TiledHeatmapCanvas _canvasOf(
  _PositionHeatmap heatmap, {
  FlightHeatmapTileCache? tileCache,
}) => TiledHeatmapCanvas(
  regionWidth: _regionWidth,
  regionHeight: _regionHeight,
  frameNumbers: _frames,
  inferBox: heatmap.inferBox,
  tileCache: tileCache,
);

/// 씨앗 탐색 상자 봉우리 (frame 6)
Future<List<(double, double, double)>> _seedPeaks(
  TiledHeatmapCanvas canvas, {
  double rightShift = 0,
}) async => <(double, double, double)>[
  for (final HeatmapPeak peak in (await canvas.findPeaksInBox(
    6,
    _seedSearchBox[0],
    _seedSearchBox[1],
    _seedSearchBox[2] + rightShift,
    _seedSearchBox[3],
  ))!)
    (peak.x, peak.y, peak.probability),
];

// 추론 상자 한 변 상한 (타일 묶음 + 여유 40px x 2 > 64 단위)
const int _maximumBoxSide = 640;

/// 상자가 640x640 이하
void _expectBoxWithinLimit(int height, int width) {
  expect(height, lessThanOrEqualTo(_maximumBoxSide));
  expect(width, lessThanOrEqualTo(_maximumBoxSide));
}

/// 타일이 상자 안 + 여유 40px (영역 경계 쪽은 경계까지)
void _expectTileInsideWithHalo(HeatmapInferenceBox box, (int, int) tile) {
  const int tileSize = HeatmapInferencePlanner.tileSize;
  const int halo = HeatmapInferencePlanner.haloPixels;
  final int tileTop = tile.$1 * tileSize, tileLeft = tile.$2 * tileSize;
  final int tileBottom = (tileTop + tileSize).clamp(0, _regionHeight);
  final int tileRight = (tileLeft + tileSize).clamp(0, _regionWidth);
  expect(box.top <= (tileTop - halo).clamp(0, _regionHeight), isTrue);
  expect(box.left <= (tileLeft - halo).clamp(0, _regionWidth), isTrue);
  expect(box.bottom >= (tileBottom + halo).clamp(0, _regionHeight), isTrue);
  expect(box.right >= (tileRight + halo).clamp(0, _regionWidth), isTrue);
}

/// 타일 범위: 영역 px 상자 [left, top, right, bottom] 을 덮는 (행, 열) 전부
List<(int, int)> _tilesCovering(List<double> box) {
  const int tileSize = HeatmapInferencePlanner.tileSize;
  return <(int, int)>[
    for (int row = box[1] ~/ tileSize; row <= box[3] ~/ tileSize; row++)
      for (
        int column = box[0] ~/ tileSize;
        column <= box[2] ~/ tileSize;
        column++
      )
        (row, column),
  ];
}

/// 추론 상자 상한 (#205): 상한 안 타일 묶음은 1회 그대로, 넘으면 묶음으로 나누고 타일 값·봉우리는 같음
/// 연장 단계 창 1개는 상자 1회 (#320)
TestRows heatmapInferencePlannerRows() {
  const HeatmapInferencePlanner planner = HeatmapInferencePlanner(
    width: _regionWidth,
    height: _regionHeight,
  );
  const int blockTiles = HeatmapInferencePlanner.maximumTileRowsPerInference;
  return <String, Future<void> Function()>{
    '추론 계획: 상한 안 타일 묶음은 상자 1개': () async {
      final List<(int, int)> tiles = <(int, int)>[
        for (int row = 3; row < 3 + blockTiles; row++)
          for (int column = 1; column < 1 + blockTiles; column++) (row, column),
      ];
      final List<HeatmapInferencePlan> plans = planner.plan(tiles);
      expect(plans, hasLength(1));
      expect(plans.single.tiles, tiles);
      expect(plans.single.box, planner.boxOf(tiles));
    },
    '캔버스: 연장 단계 288px 창 (봉우리 반경 포함 294px) 은 상한 안 상자 1회': () async {
      final _PositionHeatmap heatmap = _PositionHeatmap();
      await _canvasOf(heatmap).findPeaksInBox(6, 401, 603, 689, 891);
      expect(heatmap.requestedBoxes, hasLength(1));
      final (int, int, int, int) box = heatmap.requestedBoxes.single;
      _expectBoxWithinLimit(box.$3, box.$4);
    },
    '추론 계획: 씨앗 탐색 상자 타일은 640x640 이하 상자 여러 개, 타일 빠짐·겹침 없음': () async {
      final List<(int, int)> tiles = _tilesCovering(_seedSearchBox);
      final List<HeatmapInferencePlan> plans = planner.plan(tiles);
      expect(plans.length, greaterThan(1));
      final List<(int, int)> planned = <(int, int)>[];
      for (final HeatmapInferencePlan plan in plans) {
        _expectBoxWithinLimit(
          plan.box.bottom - plan.box.top,
          plan.box.right - plan.box.left,
        );
        for (final (int, int) tile in plan.tiles) {
          _expectTileInsideWithHalo(plan.box, tile);
        }
        planned.addAll(plan.tiles);
      }
      expect(planned.toSet(), tiles.toSet());
      expect(planned, hasLength(tiles.length));
    },
    '추론 계획: 넓은 한 행은 상한 열 수씩 묶음': () async {
      // 상한 열 수 x 4 타일 너비 영역 > 묶음 4개
      const int columnCount = blockTiles * 4;
      const HeatmapInferencePlanner widePlanner = HeatmapInferencePlanner(
        width: columnCount * HeatmapInferencePlanner.tileSize,
        height: 512,
      );
      final List<(int, int)> tiles = <(int, int)>[
        for (int column = 0; column < columnCount; column++) (0, column),
      ];
      final List<HeatmapInferencePlan> plans = widePlanner.plan(tiles);
      expect(plans, hasLength(4));
      for (final HeatmapInferencePlan plan in plans) {
        _expectBoxWithinLimit(
          plan.box.bottom - plan.box.top,
          plan.box.right - plan.box.left,
        );
      }
      expect(<(int, int)>[for (final plan in plans) ...plan.tiles], tiles);
    },
    '캔버스: 큰 상자를 나눠 추론해도 봉우리가 작은 상자로 채운 캔버스와 같음': () async {
      final _PositionHeatmap splitHeatmap = _PositionHeatmap();
      final _PositionHeatmap smallHeatmap = _PositionHeatmap();
      final TiledHeatmapCanvas splitCanvas = _canvasOf(splitHeatmap);
      final TiledHeatmapCanvas smallCanvas = _canvasOf(smallHeatmap);
      // 기준: 타일 1개씩 작은 상자로 먼저 채움 (각 추론 상한 안)
      for (double top = 380; top < 1520; top += 200) {
        for (double left = 300; left < 800; left += 200) {
          await smallCanvas.findPeaksInBox(6, left, top, left + 1, top + 1);
        }
      }
      final List<HeatmapPeak>? splitPeaks = await splitCanvas.findPeaksInBox(
        6,
        _seedSearchBox[0],
        _seedSearchBox[1],
        _seedSearchBox[2],
        _seedSearchBox[3],
      );
      final List<HeatmapPeak>? smallPeaks = await smallCanvas.findPeaksInBox(
        6,
        _seedSearchBox[0],
        _seedSearchBox[1],
        _seedSearchBox[2],
        _seedSearchBox[3],
      );
      expect(splitHeatmap.requestedBoxes.length, greaterThan(1));
      for (final (int, int, int, int) box in splitHeatmap.requestedBoxes) {
        _expectBoxWithinLimit(box.$3, box.$4);
      }
      expect(splitPeaks, isNotEmpty);
      expect(
        <(double, double, double)>[
          for (final HeatmapPeak peak in splitPeaks!)
            (peak.x, peak.y, peak.probability),
        ],
        <(double, double, double)>[
          for (final HeatmapPeak peak in smallPeaks!)
            (peak.x, peak.y, peak.probability),
        ],
      );
    },
    '타일 보관 (#530): 같은 추론 상자는 다시 추론 없이 같은 봉우리, 다른 상자와 상한 초과는 추론': () async {
      final FlightHeatmapTileCache cache = FlightHeatmapTileCache();
      final _PositionHeatmap first = _PositionHeatmap();
      final _PositionHeatmap second = _PositionHeatmap();
      final List<(double, double, double)> expected = await _seedPeaks(
        _canvasOf(first, tileCache: cache),
      );
      final TiledHeatmapCanvas reusing = _canvasOf(second, tileCache: cache);
      expect(await _seedPeaks(reusing), expected);
      expect(second.requestedBoxes, isEmpty);
      expect(reusing.reusedInferenceCount, first.requestedBoxes.length);
      // 상자가 달라지면 재사용하지 않음
      final _PositionHeatmap wider = _PositionHeatmap();
      await _seedPeaks(_canvasOf(wider, tileCache: cache), rightShift: 200);
      expect(wider.requestedBoxes, isNotEmpty);
      // 상한 0: 아무것도 보관하지 않음
      final FlightHeatmapTileCache full = FlightHeatmapTileCache(
        maximumBytes: 0,
      );
      await _seedPeaks(_canvasOf(_PositionHeatmap(), tileCache: full));
      final _PositionHeatmap again = _PositionHeatmap();
      await _seedPeaks(_canvasOf(again, tileCache: full));
      expect(full.storedBytes, 0);
      expect(again.requestedBoxes, hasLength(first.requestedBoxes.length));
    },
  };
}
