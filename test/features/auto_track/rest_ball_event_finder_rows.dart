import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_event_finder.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

// s3.py 정답: /tmp/ball124/m6_v1/golden_s3.py 생성 (합성 히트맵 40x32, 45프레임)
const String _goldenPath =
    'test/features/auto_track/fixtures/rest_ball_event_golden.json';
// 실수 허용 오차 (정답 JSON 소수 6자리 + float32 합산 차이)
const double _tolerance = 1e-4;

/// 확인 행 (학습 모델 경로 표 ball_model_path_test.dart 에서 함께 실행, 시험 수 예산 #109)
TestRows restBallEventRows() {
  final Map<String, dynamic> golden =
      jsonDecode(File(_goldenPath).readAsStringSync()) as Map<String, dynamic>;
  return <String, void Function()>{
    for (final dynamic goldenCase in golden['cases'] as List<dynamic>)
      goldenCase['name'] as String: () =>
          _expectCaseMatches(golden, goldenCase as Map<String, dynamic>),
    '이탈 허용 범위 (짝수 반올림)': () {
      for (final dynamic row in golden['candidate_ranges'] as List<dynamic>) {
        final List<dynamic> range = row as List<dynamic>;
        final ({int first, int last}) allowed =
            RestBallEventFinder.findAllowedDepartureRange(
              range[0] as int,
              (range[1] as num).toDouble(),
            );
        expect(
          <int>[allowed.first, allowed.last],
          <dynamic>[range[2], range[3]],
        );
      }
    },
  };
}

/// 정답 1건 대조: 봉우리 > 문턱 묶음마다 자취·자리 값 > 사건
void _expectCaseMatches(
  Map<String, dynamic> golden,
  Map<String, dynamic> goldenCase,
) {
  final List<HeatmapPlane> heatmaps = _decodeHeatmaps(golden, goldenCase);
  final double peakFloor = (golden['peak_floor'] as num).toDouble();
  (goldenCase['peaks'] as Map<String, dynamic>).forEach((
    String frame,
    dynamic expectedPeaks,
  ) {
    final List<HeatmapPeak> peaks = RestBallEventFinder.findFramePeaks(
      heatmaps[int.parse(frame)],
      peakFloor,
    );
    _expectNumbers(
      <double>[
        for (final HeatmapPeak peak in peaks) ...<double>[
          peak.x,
          peak.y,
          peak.probability,
        ],
      ],
      <dynamic>[
        for (final dynamic peak in expectedPeaks as List<dynamic>)
          ...peak as List<dynamic>,
      ],
      'frame $frame peaks',
    );
  });
  for (final dynamic taus in goldenCase['by_taus'] as List<dynamic>) {
    _expectTausMatch(golden, heatmaps, taus as Map<String, dynamic>);
  }
}

/// 문턱 묶음 1개 대조: 자취(위치·순번·평균·자리 값) > 허용 범위·복귀 프레임별 사건
void _expectTausMatch(
  Map<String, dynamic> golden,
  List<HeatmapPlane> heatmaps,
  Map<String, dynamic> taus,
) {
  final double restThreshold = (taus['tau_rest'] as num).toDouble();
  final double goneThreshold = (taus['tau_gone'] as num).toDouble();
  final int downscale = golden['downscale'] as int;
  final List<RestTrack> tracks = RestBallEventFinder.findRestTracks(
    heatmaps,
    restThreshold,
    downscale,
  );
  final List<dynamic> expectedTracks = taus['tracks'] as List<dynamic>;
  expect(
    tracks.length,
    expectedTracks.length,
    reason: 'tau $restThreshold track count',
  );
  for (int index = 0; index < tracks.length; index++) {
    final RestTrack track = tracks[index];
    final Map<String, dynamic> expected =
        expectedTracks[index] as Map<String, dynamic>;
    expect(
      <int>[track.startIndex, track.restEndIndex, track.endIndex],
      <dynamic>[expected['start'], expected['rest_end'], expected['end']],
    );
    _expectNumbers(
      <double>[track.x, track.y, track.meanValue],
      <dynamic>[expected['x'], expected['y'], expected['mean']],
      'track $index',
    );
    _expectNumbers(
      RestBallEventFinder.spotValues(heatmaps, track.x, track.y),
      expected['spot'] as List<dynamic>,
      'track $index spot',
    );
  }
  final List<dynamic> origin = golden['origin'] as List<dynamic>;
  (taus['events'] as Map<String, dynamic>).forEach((
    String label,
    dynamic setting,
  ) {
    final List<dynamic> allowed = setting['allowed'] as List<dynamic>;
    final List<RestBallEvent> events = RestBallEventFinder.findEvents(
      heatmaps: heatmaps,
      frameNumbers: <int>[
        for (int index = 0; index < heatmaps.length; index++)
          (golden['first_frame_number'] as int) + index,
      ],
      originX: (origin[0] as num).toDouble(),
      originY: (origin[1] as num).toDouble(),
      downscale: downscale,
      restThreshold: restThreshold,
      goneThreshold: goneThreshold,
      allowedFirstFrame: allowed[0] as int,
      allowedLastFrame: allowed[1] as int,
      returnFrames: setting['return_frames'] as int,
    );
    final List<dynamic> expectedEvents = setting['events'] as List<dynamic>;
    expect(
      events.length,
      expectedEvents.length,
      reason: 'tau $restThreshold $label',
    );
    for (int index = 0; index < events.length; index++) {
      final RestBallEvent event = events[index];
      final List<dynamic> expected = expectedEvents[index] as List<dynamic>;
      expect(
        <int>[event.departureFrame, event.restStartFrame],
        <dynamic>[expected[0], expected[3]],
      );
      _expectNumbers(
        <double>[event.x, event.y, event.score],
        <dynamic>[expected[1], expected[2], expected[4]],
        'tau $restThreshold $label event $index',
      );
    }
  });
}

/// 프레임마다 [위치, 정수 값, ...] > float32 히트맵 (값 = 정수 / 10000)
List<HeatmapPlane> _decodeHeatmaps(
  Map<String, dynamic> golden,
  Map<String, dynamic> goldenCase,
) {
  final int width = golden['width'] as int, height = golden['height'] as int;
  final int valueScale = golden['value_scale'] as int;
  return <HeatmapPlane>[
    for (final dynamic frame in goldenCase['frames'] as List<dynamic>)
      HeatmapPlane(
        width: width,
        height: height,
        values: _decodePlane(
          frame as List<dynamic>,
          width * height,
          valueScale,
        ),
      ),
  ];
}

Float32List _decodePlane(List<dynamic> pairs, int length, int valueScale) {
  final Float32List plane = Float32List(length);
  for (int index = 0; index < pairs.length; index += 2) {
    plane[pairs[index] as int] = (pairs[index + 1] as int) / valueScale;
  }
  return plane;
}

void _expectNumbers(List<double> actual, List<dynamic> expected, String label) {
  expect(actual.length, expected.length, reason: '$label length');
  for (int index = 0; index < actual.length; index++) {
    expect(
      actual[index],
      closeTo((expected[index] as num).toDouble(), _tolerance),
      reason: '$label [$index]',
    );
  }
}
