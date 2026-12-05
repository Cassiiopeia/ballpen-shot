import 'dart:typed_data';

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

TiledHeatmapCanvas _canvasOf(_PositionHeatmap heatmap) => TiledHeatmapCanvas(
  regionWidth: _regionWidth,
  regionHeight: _regionHeight,
  frameNumbers: _frames,
  inferBox: heatmap.inferBox,
);

/// 상자 화소 수
int _pixelsOf(HeatmapInferenceBox box) =>
    (box.right - box.left) * (box.bottom - box.top);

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

/// 추론 상자 상한 (#205): 상한 안은 1회 그대로, 넘으면 행 묶음으로 나누고 타일 값·봉우리는 같음
TestRows heatmapInferencePlannerRows() {
  const HeatmapInferencePlanner planner = HeatmapInferencePlanner(
    width: _regionWidth,
    height: _regionHeight,
  );
  return <String, Future<void> Function()>{
    '추론 계획: 상한 안 타일 묶음은 상자 1개 (연장 단계 2x2 타일 그대로)': () async {
      final List<(int, int)> tiles = <(int, int)>[
        (3, 1),
        (3, 2),
        (4, 1),
        (4, 2),
      ];
      final List<HeatmapInferencePlan> plans = planner.plan(tiles);
      expect(plans, hasLength(1));
      expect(plans.single.tiles, tiles);
      expect(plans.single.box, planner.boxOf(tiles));
    },
    '추론 계획: 씨앗 상자 타일(6행 x 3열)은 상한 이하 상자 여러 개, 타일 빠짐·겹침 없음': () async {
      final List<(int, int)> tiles = <(int, int)>[
        for (int row = 1; row <= 6; row++)
          for (int column = 1; column <= 3; column++) (row, column),
      ];
      expect(
        _pixelsOf(planner.boxOf(tiles)),
        greaterThan(HeatmapInferencePlanner.maximumInferencePixels),
      );
      final List<HeatmapInferencePlan> plans = planner.plan(tiles);
      expect(plans.length, greaterThan(1));
      final List<(int, int)> planned = <(int, int)>[];
      for (final HeatmapInferencePlan plan in plans) {
        expect(
          _pixelsOf(plan.box),
          lessThanOrEqualTo(HeatmapInferencePlanner.maximumInferencePixels),
        );
        for (final (int, int) tile in plan.tiles) {
          _expectTileInsideWithHalo(plan.box, tile);
        }
        planned.addAll(plan.tiles);
      }
      expect(planned.toSet(), tiles.toSet());
      expect(planned, hasLength(tiles.length));
    },
    '추론 계획: 한 행이 상한을 넘는 넓은 영역은 열 묶음으로': () async {
      const HeatmapInferencePlanner widePlanner = HeatmapInferencePlanner(
        width: 4096,
        height: 512,
      );
      final List<(int, int)> tiles = <(int, int)>[
        for (int column = 0; column < 16; column++) (0, column),
      ];
      final List<HeatmapInferencePlan> plans = widePlanner.plan(tiles);
      expect(plans.length, greaterThan(1));
      for (final HeatmapInferencePlan plan in plans) {
        expect(
          _pixelsOf(plan.box),
          lessThanOrEqualTo(HeatmapInferencePlanner.maximumInferencePixels),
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
        expect(
          box.$3 * box.$4,
          lessThanOrEqualTo(HeatmapInferencePlanner.maximumInferencePixels),
        );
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
  };
}
