import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/domain/ball_flight_simulator.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';

// 공 궤적 모양 불변식(#53): 상승 > 정점 1개 > 하강, 좌우 반전·루프·자기 교차 없음, 물리 비행과 일관

const int sweepStepCount = 160;
const int randomCaseCount = 400;
const int randomSeed = 5353;

TrajectoryPoint pointAt(int milliseconds, double x, double y) =>
    TrajectoryPoint(
      time: Duration(milliseconds: milliseconds),
      position: Offset(x, y),
    );

List<Offset> sweepCurve(TrajectoryCurve curve) => <Offset>[
  for (int step = 0; step <= sweepStepCount; step++)
    curve.positionAtProgress(step / sweepStepCount),
];

/// 무작위 점: 화면 어디든, 시각은 불규칙 증가
List<TrajectoryPoint> randomPoints(math.Random random) {
  final int count = 2 + random.nextInt(11);
  int milliseconds = random.nextInt(2000);
  return <TrajectoryPoint>[
    for (int index = 0; index < count; index++)
      pointAt(
        milliseconds += 20 + random.nextInt(600),
        random.nextDouble(),
        random.nextDouble(),
      ),
  ];
}

/// 두 선분의 교차 여부 (끝점 접촉 제외)
bool isCrossing(
  Offset firstStart,
  Offset firstEnd,
  Offset secondStart,
  Offset secondEnd,
) {
  double orientation(Offset origin, Offset first, Offset second) =>
      (first.dx - origin.dx) * (second.dy - origin.dy) -
      (first.dy - origin.dy) * (second.dx - origin.dx);
  final double a = orientation(firstStart, firstEnd, secondStart);
  final double b = orientation(firstStart, firstEnd, secondEnd);
  final double c = orientation(secondStart, secondEnd, firstStart);
  final double d = orientation(secondStart, secondEnd, firstEnd);
  const double tolerance = 1e-12;
  return a * b < -tolerance && c * d < -tolerance;
}

/// 필드 영상 모양 재현: 거의 수직 상승 > 둥근 정점 > 약간 기울어 하강 (정규화 좌표, 세로 영상)
List<TrajectoryPoint> fieldShapePoints({double noise = 0}) {
  final random = math.Random(7);
  return <TrajectoryPoint>[
    for (int index = 0; index <= 9; index++)
      () {
        final double ratio = index / 9;
        return pointAt(
          1000 + 150 * index,
          0.62 + 0.18 * ratio + noise * (random.nextDouble() - 0.5),
          0.80 -
              2.0 * ratio * (1 - ratio) * 1.0 +
              noise * (random.nextDouble() - 0.5),
        );
      }(),
  ];
}

void main() {
  group('무작위 입력에서 공다운 모양', () {
    final random = math.Random(randomSeed);
    final cases = <List<TrajectoryPoint>>[
      for (int index = 0; index < randomCaseCount; index++)
        randomPoints(random),
    ];

    test('좌우 방향 반전 없음, 정점은 최대 1개이고 오른 뒤 내려옴', () {
      for (final points in cases) {
        final sweep = sweepCurve(TrajectoryCurve.fromPoints(points));
        var horizontalSign = 0;
        var verticalSign = 0;
        var verticalChangeCount = 0;
        for (int index = 1; index < sweep.length; index++) {
          final step = sweep[index] - sweep[index - 1];
          const tolerance = 1e-9;
          if (step.dx.abs() > tolerance) {
            final sign = step.dx > 0 ? 1 : -1;
            if (horizontalSign != 0) expect(sign, horizontalSign);
            horizontalSign = sign;
          }
          if (step.dy.abs() > tolerance) {
            final sign = step.dy > 0 ? 1 : -1;
            if (verticalSign != 0 && sign != verticalSign) {
              verticalChangeCount++;
              // 방향이 바뀐다면 상승(y 감소) > 하강(y 증가) 순서만 허용
              expect(verticalSign, -1);
              expect(sign, 1);
            }
            verticalSign = sign;
          }
        }
        expect(verticalChangeCount, lessThanOrEqualTo(1));
      }
    });

    test('루프·자기 교차가 없음', () {
      for (final points in cases) {
        final sweep = sweepCurve(TrajectoryCurve.fromPoints(points));
        var crossingCount = 0;
        for (int first = 0; first < sweep.length - 1; first++) {
          for (int second = first + 2; second < sweep.length - 1; second++) {
            if (isCrossing(
              sweep[first],
              sweep[first + 1],
              sweep[second],
              sweep[second + 1],
            )) {
              crossingCount++;
            }
          }
        }
        expect(crossingCount, 0);
      }
    });

    test('시각 t까지 그린 길이는 정점을 지나는 중에도 앞부분이 그대로', () {
      for (final points in cases) {
        final curve = TrajectoryCurve.fromPoints(points);
        final fullSweep = sweepCurve(curve);
        var previousHeadIndex = 0;
        final spanMicroseconds =
            (curve.endTime - curve.startTime).inMicroseconds;
        for (int step = 1; step <= 40; step++) {
          final time =
              curve.startTime +
              Duration(microseconds: spanMicroseconds * step ~/ 40);
          final headProgress = curve.progressAt(time);
          final visible = curve.samplesBetween(0, headProgress);
          // 보이는 구간의 점은 항상 같은 곡선 위 (곡선 전체 표본과 같은 모양)
          for (int index = 0; index < visible.length - 1; index++) {
            expect(visible[index], curve.samples[index]);
          }
          final headIndex = (headProgress * sweepStepCount).floor();
          expect(headIndex, greaterThanOrEqualTo(previousHeadIndex));
          previousHeadIndex = headIndex;
        }
        expect(fullSweep.first, curve.samples.first);
      }
    });
  });

  group('필드 영상 사례 모양', () {
    test('깨끗한 점: 정점 1개의 단일 포물선, 점에 가깝게 지남', () {
      final points = fieldShapePoints();
      final curve = TrajectoryCurve.fromPoints(points);
      final sweep = sweepCurve(curve);
      final apexIndex = sweep.indexOf(
        sweep.reduce((a, b) => a.dy < b.dy ? a : b),
      );
      expect(apexIndex, greaterThan(sweepStepCount ~/ 5));
      expect(apexIndex, lessThan(sweepStepCount * 4 ~/ 5));
      for (final point in points) {
        final nearest = curve.samples
            .map((sample) => (sample - point.position).distance)
            .reduce(math.min);
        expect(nearest, lessThan(0.02));
      }
    });

    test('점에 잡음이 있어도 같은 모양 (곡선이 깨끗한 곡선 근처)', () {
      final clean = TrajectoryCurve.fromPoints(fieldShapePoints());
      final noisy = TrajectoryCurve.fromPoints(
        fieldShapePoints(noise: 0.03),
        isOutlierRejectionEnabled: true,
      );
      double deviation = 0;
      for (int step = 0; step <= 50; step++) {
        deviation = math.max(
          deviation,
          (clean.positionAtProgress(step / 50) -
                  noisy.positionAtProgress(step / 50))
              .distance,
        );
      }
      expect(deviation, lessThan(0.05));
    });

    test('정점이 두 번 생기는 관측(올랐다 내렸다 다시 오름)도 정점 1개 포물선으로', () {
      final curve = TrajectoryCurve.fromPoints(<TrajectoryPoint>[
        pointAt(0, 0.7, 0.8),
        pointAt(100, 0.68, 0.5),
        pointAt(200, 0.66, 0.6),
        pointAt(300, 0.64, 0.4),
        pointAt(400, 0.62, 0.55),
        pointAt(500, 0.60, 0.3),
      ]);
      final sweep = sweepCurve(curve);
      var directionChangeCount = 0;
      for (int index = 2; index < sweep.length; index++) {
        final before = sweep[index - 1].dy - sweep[index - 2].dy;
        final after = sweep[index].dy - sweep[index - 1].dy;
        if (before * after < 0) directionChangeCount++;
      }
      expect(directionChangeCount, lessThanOrEqualTo(1));
    });
  });

  group('물리 비행(BallFlightSimulator)과 일관', () {
    // 카메라 뒤에서 본 비행: 시뮬레이션 > 화면 투영(세로 영상 1080x1920) 점
    List<TrajectoryPoint> projectedFlight({
      required double sideVelocity,
      required double upVelocity,
      required double forwardVelocity,
      required double backspinRpm,
      required Duration gap,
    }) {
      const frameWidth = 1080.0;
      const frameHeight = 1920.0;
      const focalLength = 1400.0;
      final samples = BallFlightSimulator.simulate(
        startPosition: (right: 0.5, up: -1.2, forward: 10),
        startVelocity: (
          right: sideVelocity,
          up: upVelocity,
          forward: forwardVelocity,
        ),
        backspinRpm: backspinRpm,
      );
      final points = <TrajectoryPoint>[];
      for (
        double seconds = 0;
        seconds <= samples.last.elapsedSeconds;
        seconds += gap.inMicroseconds / 1e6
      ) {
        final sample =
            samples[(seconds / BallFlightSimulator.stepSeconds).round().clamp(
              0,
              samples.length - 1,
            )];
        final scale = focalLength / sample.position.forward;
        final x = (frameWidth / 2 + sample.position.right * scale) / frameWidth;
        final y = (frameHeight / 2 - sample.position.up * scale) / frameHeight;
        if (x < 0 || x > 1 || y < 0 || y > 1) break;
        points.add(
          TrajectoryPoint(
            time: Duration(microseconds: (seconds * 1e6).round()),
            position: Offset(x, y),
          ),
        );
      }
      return points;
    }

    test('시뮬레이션 비행의 앞쪽 점으로 피팅해도 그 점 근처를 지나고 정점 1개', () {
      for (final spec in <(double, double, double, double)>[
        (2, 22, 45, 2800),
        (-4, 28, 55, 2500),
        (1, 18, 40, 6000),
      ]) {
        final truth = projectedFlight(
          sideVelocity: spec.$1,
          upVelocity: spec.$2,
          forwardVelocity: spec.$3,
          backspinRpm: spec.$4,
          gap: const Duration(milliseconds: 100),
        );
        expect(truth.length, greaterThan(4), reason: '$spec');
        // 비행 앞쪽 절반을 관측 점으로 사용
        final observed = truth.sublist(0, math.max(4, truth.length ~/ 2));
        final curve = TrajectoryCurve.fromPoints(observed);
        for (final point in observed) {
          // 모양: 곡선 위 가장 가까운 표본까지, 시각: 그 시각의 머리 위치까지
          final shapeDistance = curve.samples
              .map((sample) => (sample - point.position).distance)
              .reduce(math.min);
          final timedDistance =
              (curve.positionAt(point.time)! - point.position).distance;
          expect(shapeDistance, lessThan(0.04), reason: '$spec ${point.time}');
          expect(timedDistance, lessThan(0.06), reason: '$spec ${point.time}');
        }
        final sweep = sweepCurve(curve);
        var directionChangeCount = 0;
        for (int index = 2; index < sweep.length; index++) {
          final before = sweep[index - 1].dy - sweep[index - 2].dy;
          final after = sweep[index].dy - sweep[index - 1].dy;
          if (before * after < 0) directionChangeCount++;
        }
        expect(directionChangeCount, lessThanOrEqualTo(1), reason: '$spec');
      }
    });
  });
}
