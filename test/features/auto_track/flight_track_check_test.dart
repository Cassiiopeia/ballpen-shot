import 'package:ballpen_shot/features/auto_track/domain/flight_dot_types.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_track_check.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_track_selector.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:flutter_test/flutter_test.dart';

/// 순번·위치(px) 목록 > 선택 경로와 정규화 화면 점 (화면 1080x1920)
(SelectedFlightTrack, List<TimedScreenPoint>) _track(
  List<(int, double, double)> samples,
) {
  final List<LinkedFlightDot> points = <LinkedFlightDot>[
    for (final (int sample, double x, double y) in samples)
      (frameIndex: sample, dot: (x: x, y: y, response: -8, brownness: 0)),
  ];
  return (
    (points: points, score: 20, isDebris: false, isTerminated: true),
    <TimedScreenPoint>[
      for (final (int sample, double x, double y) in samples)
        (timeSeconds: sample / 30, x: x / 1080, y: y / 1920),
    ],
  );
}

String? _reject(
  List<(int, double, double)> samples, {
  bool isDensityChecked = true,
}) {
  final (SelectedFlightTrack track, List<TimedScreenPoint> points) = _track(
    samples,
  );
  return FlightTrackCheck.findRejection(
    track,
    points,
    ballX: 540 / 1080,
    ballY: 1600 / 1920,
    ballReferenceX: 540,
    ballReferenceY: 1600,
    frameAspectRatio: 1080 / 1920,
    isDensityChecked: isDensityChecked,
  );
}

void main() {
  test('고르게 솟는 경로는 느려도 채택 (칩샷: 한 걸음 8px)', () {
    expect(
      _reject(<(int, double, double)>[
        for (int step = 1; step <= 8; step++) (step, 540, 1500 - 8.0 * step),
      ]),
      isNull,
    );
  });

  test('검출이 듬성한 경로는 기각 (나무·구름 잡음 연결), 정리 전 전체 경로는 밀도 제외 (#238)', () {
    const List<(int, double, double)> sparse = <(int, double, double)>[
      (1, 540, 1400),
      (8, 540, 1100),
      (16, 540, 900),
      (24, 540, 800),
    ];
    expect(_reject(sparse), 'sparse detections');
    expect(_reject(sparse, isDensityChecked: false), isNull);
  });

  test('초반에 걸음 속도가 급감하면 기각 (팔·몸에 붙은 경로)', () {
    expect(
      _reject(<(int, double, double)>[
        (1, 540, 1400),
        (2, 540, 1380),
        (3, 540, 1378),
        (4, 540, 1376),
        (5, 540, 1374),
      ]),
      'early stall',
    );
  });

  test('아래로 가는 경로는 발사 방향 위반', () {
    expect(
      _reject(<(int, double, double)>[
        for (int step = 1; step <= 6; step++) (step, 540, 1600 + 30.0 * step),
      ]),
      contains('downward'),
    );
  });

  test('공에서 이어지지 않고 높은 하늘을 옆으로 흐르는 경로는 출발 방향 기각', () {
    expect(
      _reject(<(int, double, double)>[
        for (int step = 1; step <= 6; step++)
          (step, 600 - 26.0 * step, 500 + 2.0 * step),
      ]),
      'start direction',
    );
  });

  test('늦게 잡혀 원근으로 40도쯤 꺾인 출발은 채택', () {
    expect(
      _reject(<(int, double, double)>[
        for (int step = 0; step < 6; step++)
          (10 + step, 500 - 20.0 * step, 1000 - 20.0 * step),
      ]),
      isNull,
    );
  });

  test('사람에 가려 늦게 잡힌 왼쪽 발사: 정규화 46도지만 원본 px 30도면 채택 (#233)', () {
    // 공 (540, 1600) > 첫 점 (160, 940): 정규화 dx 0.35·dy 0.34, px dx 380·dy 660
    expect(
      _reject(<(int, double, double)>[
        for (int step = 0; step < 8; step++)
          (9 + step, 160 - 4.0 * step, 940 - 8.0 * step),
      ]),
      isNull,
    );
  });

  test('원본 px 로도 45도를 넘는 옆 발사는 기각', () {
    // 공 > 첫 점 px dx 400·dy 300 (53도), 정규화 67도
    expect(
      _reject(<(int, double, double)>[
        for (int step = 0; step < 8; step++)
          (2 + step, 140 - 30.0 * step, 1300 - 22.0 * step),
      ]),
      contains('deg from up'),
    );
  });
}
