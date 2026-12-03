import 'package:ballpen_shot/features/auto_track/domain/flight_dot_types.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_progress_trimmer.dart';
import 'package:flutter_test/flutter_test.dart';

/// 위치(px) 목록 > 순번 1부터 연결 점
List<LinkedFlightDot> _points(List<(double, double)> positions) =>
    <LinkedFlightDot>[
      for (final (int index, (double x, double y)) in positions.indexed)
        (frameIndex: index + 1, dot: (x: x, y: y, response: -8, brownness: 0)),
    ];

void main() {
  test('곧게 솟는 공의 가로 흔들림(4px)은 방향 바뀜으로 안 셈', () {
    final List<LinkedFlightDot> points = _points(<(double, double)>[
      for (int step = 0; step < 12; step++)
        (step.isEven ? 540 : 544, 1400 - 30.0 * step),
    ]);
    expect(FlightProgressTrimmer.countMonotonicPrefix(points), points.length);
  });

  test('상승 > 정점 > 하강, 가로 한 번 꺾임(휘는 공)은 끝까지 유지', () {
    final List<LinkedFlightDot> points = _points(<(double, double)>[
      (540, 1400),
      (520, 1300),
      (505, 1230),
      (500, 1190),
      (510, 1180),
      (525, 1190),
      (545, 1220),
      (570, 1260),
    ]);
    expect(FlightProgressTrimmer.countMonotonicPrefix(points), points.length);
  });

  test('가로 방향이 두 번 바뀌는 고리 모양 뒤쪽은 잘라냄 (흙 조각·잡음 연결)', () {
    final List<LinkedFlightDot> points = _points(<(double, double)>[
      (540, 1400),
      (600, 1200),
      (650, 1100),
      (640, 1050),
      (600, 1080),
      (620, 1150),
      (700, 1200),
    ]);
    // 오른쪽 > 왼쪽(1번) > 오른쪽(2번)이 시작되는 점부터 버림
    expect(FlightProgressTrimmer.countMonotonicPrefix(points), 5);
  });

  test('처음부터 내려가는 경로는 내려감이 드러난 점부터 버림 (높은 하늘에서 옆으로 흐르는 점)', () {
    final List<LinkedFlightDot> points = _points(<(double, double)>[
      for (int step = 0; step < 10; step++)
        (612 - 26.0 * step, 480 + 2.5 * step),
    ]);
    expect(FlightProgressTrimmer.countMonotonicPrefix(points), 3);
  });

  test('하강 뒤 다시 오르면 그 점부터 버림', () {
    final List<LinkedFlightDot> points = _points(<(double, double)>[
      (540, 1400),
      (545, 1300),
      (550, 1260),
      (555, 1280),
      (560, 1320),
      (565, 1250),
    ]);
    expect(FlightProgressTrimmer.countMonotonicPrefix(points), 5);
  });

  test('빈 칸이 4순번을 넘으면 그 뒤 점은 버림 (공을 놓친 뒤 다른 점에 이어 붙은 끝 꺾임)', () {
    final List<LinkedFlightDot> points = <LinkedFlightDot>[
      for (final (int frameIndex, double x, double y)
          in <(int, double, double)>[
            (1, 540, 1400),
            (2, 538, 1340),
            (3, 536, 1290),
            (8, 534, 1200),
            (14, 640, 1180),
            (15, 660, 1182),
          ])
        (frameIndex: frameIndex, dot: (x: x, y: y, response: -8, brownness: 0)),
    ];
    // 3 > 8 은 빈 칸 4순번(허용), 8 > 14 는 5순번(초과)
    expect(FlightProgressTrimmer.countContinuousPrefix(points), 4);
  });
}
