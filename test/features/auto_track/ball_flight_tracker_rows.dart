import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/tiled_heatmap_canvas.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

// 기준값: /tmp/ball124/m6_v1/golden_flight.py (원본 flight_track·flight2_track·TiledPeaks 실행 결과)
const String _goldenPath =
    'test/features/auto_track/fixtures/ball_flight_golden.json';
// 실수 비교 허용 오차
const double _tolerance = 1e-6;
// 캔버스 기준값 프레임 목록 (5·9 는 첫·끝 순번이라 추론 불가)
const List<int> _canvasFrames = <int>[5, 6, 7, 8, 9];

/// 합성 히트맵 화소 (생성기 heat_value 와 같은 식: 정수 연산 + k/256, 심은 구역은 바닥값·평지 동률)
double _syntheticHeat(int x, int y) {
  if (x >= 300 && x < 340 && y >= 10 && y < 50) {
    if (x == 320 && y == 30) return 0.03;
    if ((x == 310 || x == 311) && y == 20) return 0.5;
    if (x == 330 && y == 40) return 0.0299;
    return 0;
  }
  final int hash = (x * 7919 + y * 104729 + ((x * y) % 1009) * 31) % 4093;
  return hash % 3 == 0 ? ((hash * 37) % 256) / 256 : 0;
}

/// 영역 전체 합성 히트맵 + 그 일부를 잘라 주는 추론 흉내 (호출 인자 기록·모양 확인)
class _SyntheticHeatmap {
  _SyntheticHeatmap(this.width, this.height)
    : pixels = Float32List.fromList(<double>[
        for (int y = 0; y < height; y++)
          for (int x = 0; x < width; x++) _syntheticHeat(x, y),
      ]);

  final int width;
  final int height;
  final Float32List pixels;
  final List<(int, int, int, int)> requestedBoxes = <(int, int, int, int)>[];

  Future<Float32List> inferBox(
    int frame,
    int top,
    int left,
    int boxHeight,
    int boxWidth,
  ) async {
    // 상자 모양: 시작 8 배수, 크기 64 배수 또는 영역 크기, 영역 안
    expect(top % 8, 0);
    expect(left % 8, 0);
    expect(boxHeight % 64 == 0 || boxHeight == height, isTrue);
    expect(boxWidth % 64 == 0 || boxWidth == width, isTrue);
    expect(top + boxHeight <= height && left + boxWidth <= width, isTrue);
    requestedBoxes.add((top, left, boxHeight, boxWidth));
    final Float32List heatmap = Float32List(boxHeight * boxWidth);
    for (int y = 0; y < boxHeight; y++) {
      final int start = (top + y) * width + left;
      heatmap.setRange(y * boxWidth, (y + 1) * boxWidth, pixels, start);
    }
    return heatmap;
  }
}

/// 원본 dict 봉우리 공급 흉내: 상자와 무관하게 그 프레임 봉우리 전부 (거르기는 추적기 몫), 요청 순서 기록
class _GoldenPeakSource implements FlightPeakSource {
  _GoldenPeakSource(this.peaksByFrame);

  final Map<int, List<HeatmapPeak>> peaksByFrame;
  // 요청 기록: (프레임, 요청 시점까지 도달한 마지막 앞 프레임, 없으면 null)
  final List<(int, int?)> requests = <(int, int?)>[];
  final List<int> reachedFrames = <int>[];
  final List<int> keepThroughFrames = <int>[];

  @override
  Future<List<HeatmapPeak>?> findPeaksInBox(
    int frame,
    double left,
    double top,
    double right,
    double bottom,
  ) async {
    requests.add((frame, reachedFrames.isEmpty ? null : reachedFrames.last));
    return peaksByFrame[frame];
  }

  @override
  void onForwardFrameReached(int frame, {required int keepThroughFrame}) {
    reachedFrames.add(frame);
    keepThroughFrames.add(keepThroughFrame);
  }
}

List<HeatmapPeak> _toPeaks(List<dynamic> rows) => <HeatmapPeak>[
  for (final List<dynamic> row in rows.cast<List<dynamic>>())
    HeatmapPeak(
      x: (row[0] as num).toDouble(),
      y: (row[1] as num).toDouble(),
      probability: (row[2] as num).toDouble(),
    ),
];

void _expectPeaksEqual(List<HeatmapPeak> actual, List<dynamic> expected) {
  final List<HeatmapPeak> expectedPeaks = _toPeaks(expected);
  expect(actual.length, expectedPeaks.length);
  for (int index = 0; index < actual.length; index++) {
    expect(actual[index].x, expectedPeaks[index].x, reason: 'peak $index x');
    expect(actual[index].y, expectedPeaks[index].y, reason: 'peak $index y');
    expect(
      actual[index].probability,
      closeTo(expectedPeaks[index].probability, _tolerance),
      reason: 'peak $index probability',
    );
  }
}

void _expectChainEqual(List<FlightChainPoint> actual, List<dynamic> expected) {
  expect(actual.length, expected.length);
  for (int index = 0; index < actual.length; index++) {
    final List<dynamic> row = expected[index] as List<dynamic>;
    expect(actual[index].frame, row[0], reason: 'point $index frame');
    expect(actual[index].x, closeTo((row[1] as num).toDouble(), _tolerance));
    expect(actual[index].y, closeTo((row[2] as num).toDouble(), _tolerance));
    expect(
      actual[index].probability,
      closeTo((row[3] as num).toDouble(), _tolerance),
    );
  }
}

Future<List<FlightChainPoint>> _trackGoldenCase(
  Map<String, dynamic> goldenCase,
  BallFlightTrackerSettings settings, {
  _GoldenPeakSource? source,
}) {
  final Map<String, dynamic> peakRows =
      goldenCase['peaks'] as Map<String, dynamic>;
  return BallFlightTracker.track(
    source ??
        _GoldenPeakSource(<int, List<HeatmapPeak>>{
          for (final MapEntry<String, dynamic> entry in peakRows.entries)
            int.parse(entry.key): _toPeaks(entry.value as List<dynamic>),
        }),
    restX: (goldenCase['rest_x'] as num).toDouble(),
    restY: (goldenCase['rest_y'] as num).toDouble(),
    impactFrame: goldenCase['impact'] as int,
    lastFrame: goldenCase['last_frame'] as int,
    settings: settings,
  );
}

/// 상자별 캔버스 봉우리 == 원본 영역 전체 maximum_filter(nearest) 봉우리, 타일 재사용
Future<void> _checkCanvasPeaks(Map<String, dynamic> canvasGolden) async {
  final int width = (canvasGolden['region_width'] as int) ~/ 8 * 8;
  final int height = (canvasGolden['region_height'] as int) ~/ 8 * 8;
  final _SyntheticHeatmap heatmap = _SyntheticHeatmap(width, height);
  final TiledHeatmapCanvas canvas = TiledHeatmapCanvas(
    regionWidth: canvasGolden['region_width'] as int,
    regionHeight: canvasGolden['region_height'] as int,
    frameNumbers: _canvasFrames,
    inferBox: heatmap.inferBox,
  );
  final List<dynamic> boxes = canvasGolden['boxes'] as List<dynamic>;
  for (final Map<String, dynamic> row in boxes.cast<Map<String, dynamic>>()) {
    final List<double> box = <double>[
      for (final dynamic edge in row['box'] as List<dynamic>)
        (edge as num).toDouble(),
    ];
    final List<HeatmapPeak>? peaks = await canvas.findPeaksInBox(
      6,
      box[0],
      box[1],
      box[2],
      box[3],
    );
    _expectPeaksEqual(peaks!, row['peaks'] as List<dynamic>);
  }
  // 추론 호출: 상자 수 이하, 기록한 추론 면적 합과 통계 일치
  expect(canvas.inferenceCallCount, heatmap.requestedBoxes.length);
  expect(canvas.inferenceCallCount, inInclusiveRange(1, boxes.length));
  expect(
    canvas.computedPixelCount,
    heatmap.requestedBoxes.fold(0, (int sum, (int, int, int, int) box) {
      return sum + box.$3 * box.$4;
    }),
  );
}

/// 추론 불가 프레임 null, 같은 상자 재요청은 추론 없음, 앞 프레임 정리 후 재추론
Future<void> _checkCanvasCaching() async {
  final _SyntheticHeatmap heatmap = _SyntheticHeatmap(456, 384);
  final TiledHeatmapCanvas canvas = TiledHeatmapCanvas(
    regionWidth: 459,
    regionHeight: 389,
    frameNumbers: _canvasFrames,
    inferBox: heatmap.inferBox,
  );
  for (final int frame in <int>[4, 5, 9]) {
    expect(await canvas.findPeaksInBox(frame, 0, 0, 100, 100), isNull);
  }
  expect(canvas.inferenceCallCount, 0);
  await canvas.findPeaksInBox(7, 100, 100, 160, 160);
  expect(canvas.inferenceCallCount, 1);
  await canvas.findPeaksInBox(7, 100, 100, 160, 160);
  await canvas.findPeaksInBox(7, 110, 105, 150, 150);
  expect(canvas.inferenceCallCount, 1);
  await canvas.findPeaksInBox(6, 100, 100, 160, 160);
  expect(canvas.inferenceCallCount, 2);
  // 9 도달: 8 미만이고 6 초과인 프레임(7) 정리, 6 은 유지
  canvas.onForwardFrameReached(9, keepThroughFrame: 6);
  await canvas.findPeaksInBox(6, 100, 100, 160, 160);
  expect(canvas.inferenceCallCount, 2);
  await canvas.findPeaksInBox(7, 100, 100, 160, 160);
  expect(canvas.inferenceCallCount, 3);
}

/// 함께 연장 확인: 앞 프레임 도달은 1씩 증가, 유지 프레임 뒤 요청은 현재 도달 프레임만 (정리된 프레임 재요청 없음)
Future<void> _checkLockstepOrder(Map<String, dynamic> goldenCase) async {
  final Map<String, dynamic> peakRows =
      goldenCase['peaks'] as Map<String, dynamic>;
  final _GoldenPeakSource source = _GoldenPeakSource(<int, List<HeatmapPeak>>{
    for (final MapEntry<String, dynamic> entry in peakRows.entries)
      int.parse(entry.key): _toPeaks(entry.value as List<dynamic>),
  });
  final List<FlightChainPoint> chain = await _trackGoldenCase(
    goldenCase,
    BallFlightTrackerSettings.m12,
    source: source,
  );
  _expectChainEqual(chain, goldenCase['m12'] as List<dynamic>);
  expect(source.reachedFrames, isNotEmpty);
  for (int index = 1; index < source.reachedFrames.length; index++) {
    expect(source.reachedFrames[index], source.reachedFrames[index - 1] + 1);
  }
  final int keepThroughFrame = source.keepThroughFrames.first;
  expect(keepThroughFrame, (goldenCase['impact'] as int) + 12 + 3);
  for (final (int frame, int? reached) in source.requests) {
    if (reached == null || frame <= keepThroughFrame) continue;
    expect(frame, reached, reason: 'forward request outside current frame');
  }
}

/// 확인 행 (학습 모델 경로 표 ball_model_path_test.dart 에서 함께 실행, 시험 수 예산 #109)
TestRows ballFlightTrackerRows() {
  final Map<String, dynamic> golden =
      jsonDecode(File(_goldenPath).readAsStringSync()) as Map<String, dynamic>;
  final List<Map<String, dynamic>> trackerCases =
      (golden['tracker'] as List<dynamic>).cast<Map<String, dynamic>>();

  return <String, Future<void> Function()>{
    '캔버스 상자 봉우리 == 영역 전체 국소 최대 (경계·소수 상자·바닥값·동률)': () =>
        _checkCanvasPeaks(golden['canvas'] as Map<String, dynamic>),
    '캔버스 추론 불가 프레임·타일 재사용·앞 프레임 정리': _checkCanvasCaching,
    for (final Map<String, dynamic> goldenCase
        in trackerCases) ...<String, Future<void> Function()>{
      'm5Default == flight_track.track: ${goldenCase['name']}': () async =>
          _expectChainEqual(
            await _trackGoldenCase(
              goldenCase,
              BallFlightTrackerSettings.m5Default,
            ),
            goldenCase['m5'] as List<dynamic>,
          ),
      'm12 == flight2_track.track(m12): ${goldenCase['name']}': () async =>
          _expectChainEqual(
            await _trackGoldenCase(goldenCase, BallFlightTrackerSettings.m12),
            goldenCase['m12'] as List<dynamic>,
          ),
    },
    '함께 연장: 프레임 순서·유지 범위 밖 재요청 없음': () =>
        _checkLockstepOrder(trackerCases.first),
  };
}
