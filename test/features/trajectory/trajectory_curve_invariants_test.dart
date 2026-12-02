import 'dart:math' as math;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_shape_fitter.dart';
import 'package:flutter_test/flutter_test.dart';

// 곡선 불변식: 임의(무작위) 입력 점에서도 급변·되돌림·꺾임이 없고, 잘라 그려도 앞부분이 같음

// 곡선을 촘촘히 훑는 칸 수
const int denseStepCount = 600;
// 무작위 입력 개수와 고정 시드 (실패 재현용)
const int randomCaseCount = 400;
const int randomSeed = 53;

TrajectoryPoint pointAt(int milliseconds, double x, double y) =>
    TrajectoryPoint(
      time: Duration(milliseconds: milliseconds),
      position: Offset(x, y),
    );

/// 진행률을 고르게 훑은 곡선 위 점
List<Offset> sweepCurve(TrajectoryCurve curve) => <Offset>[
  for (int step = 0; step <= denseStepCount; step++)
    curve.positionAtProgress(step / denseStepCount),
];

/// 무작위 입력: 점 2~12개, 위치는 화면 전체에서 마구잡이, 시각은 불규칙하게 증가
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

/// 이상 점이 섞인 포물선: 위로 올랐다 내려오는 호 위의 점 count개
List<TrajectoryPoint> parabolaPoints(int count, {int gapMilliseconds = 120}) =>
    <TrajectoryPoint>[
      for (int index = 0; index < count; index++)
        () {
          final double ratio = index / (count - 1);
          return pointAt(
            1000 + gapMilliseconds * index,
            0.2 + 0.6 * ratio,
            0.8 - 2.4 * ratio * (1 - ratio) * 1.0,
          );
        }(),
    ];

double maximumSampleDeviation(TrajectoryCurve first, TrajectoryCurve second) {
  double deviation = 0;
  for (int step = 0; step <= 100; step++) {
    final double progress = step / 100;
    deviation = math.max(
      deviation,
      (first.positionAtProgress(progress) - second.positionAtProgress(progress))
          .distance,
    );
  }
  return deviation;
}

void main() {
  group('무작위 입력 불변식', () {
    final random = math.Random(randomSeed);
    final cases = <List<TrajectoryPoint>>[
      for (int index = 0; index < randomCaseCount; index++)
        randomPoints(random),
    ];

    test('모든 표본·진행률이 유한하고 진행률은 0..1에서 줄지 않음', () {
      for (final points in cases) {
        for (final isRejectionEnabled in <bool>[false, true]) {
          final curve = TrajectoryCurve.fromPoints(
            points,
            isOutlierRejectionEnabled: isRejectionEnabled,
          );
          expect(curve.samples.every((sample) => sample.isFinite), isTrue);
          var previousProgress = 0.0;
          final spanMicroseconds =
              (curve.endTime - curve.startTime).inMicroseconds;
          for (int step = 0; step <= 200; step++) {
            final time =
                curve.startTime +
                Duration(microseconds: spanMicroseconds * step ~/ 200);
            final progress = curve.progressAt(time);
            expect(progress, inInclusiveRange(0, 1));
            expect(progress, greaterThanOrEqualTo(previousProgress));
            previousProgress = progress;
          }
          expect(previousProgress, 1);
        }
      }
    });

    test('곡률 상한을 넘지 않음', () {
      for (final points in cases) {
        final curve = TrajectoryCurve.fromPoints(points);
        final sweep = sweepCurve(curve);
        for (int index = 1; index < sweep.length - 1; index++) {
          final before = sweep[index] - sweep[index - 1];
          final after = sweep[index + 1] - sweep[index];
          if (before.distance < 1e-6 || after.distance < 1e-6) continue;
          final turning = math.atan2(
            before.dx * after.dy - before.dy * after.dx,
            before.dx * after.dx + before.dy * after.dy,
          );
          final arcLength = (before.distance + after.distance) / 2;
          // 유한차분 곡률 = 꺾인 각 / 호 길이 (여유 1.5배)
          expect(
            turning.abs() / arcLength,
            lessThanOrEqualTo(TrajectoryShapeFitter.maximumCurvature * 1.5),
          );
        }
      }
    });

    test('한쪽으로만 휘고(S자 없음) 총 꺾임이 180도 미만(되돌림 없음)', () {
      for (final points in cases) {
        final curve = TrajectoryCurve.fromPoints(points);
        final sweep = sweepCurve(curve);
        var positiveTurning = 0.0;
        var negativeTurning = 0.0;
        for (int index = 1; index < sweep.length - 1; index++) {
          final before = sweep[index] - sweep[index - 1];
          final after = sweep[index + 1] - sweep[index];
          if (before.distance < 1e-6 || after.distance < 1e-6) continue;
          final turning = math.atan2(
            before.dx * after.dy - before.dy * after.dx,
            before.dx * after.dx + before.dy * after.dy,
          );
          if (turning > 0) positiveTurning += turning;
          if (turning < 0) negativeTurning -= turning;
        }
        // 부동소수 잡음만큼은 허용
        expect(math.min(positiveTurning, negativeTurning), lessThan(0.02));
        expect(math.max(positiveTurning, negativeTurning), lessThan(math.pi));
      }
    });

    test('시각이 늘 때 머리가 지나온 길을 되돌아가지 않음', () {
      for (final points in cases) {
        final curve = TrajectoryCurve.fromPoints(points);
        var previousProgress = 0.0;
        final spanMicroseconds =
            (curve.endTime - curve.startTime).inMicroseconds;
        for (int step = 0; step <= 100; step++) {
          final time =
              curve.startTime +
              Duration(microseconds: spanMicroseconds * step ~/ 100);
          final progress = curve.progressAt(time);
          expect(progress, greaterThanOrEqualTo(previousProgress));
          previousProgress = progress;
        }
      }
    });

    test('잘라 그려도 앞부분이 같음 (짧은 구간 표본 = 긴 구간 표본의 앞부분)', () {
      for (final points in cases) {
        final curve = TrajectoryCurve.fromPoints(points);
        final longer = curve.samplesBetween(0, 0.9);
        for (final endProgress in <double>[0.2, 0.45, 0.7]) {
          final shorter = curve.samplesBetween(0, endProgress);
          // 마지막 점(보간 끝점)을 뺀 나머지는 같은 표본
          for (int index = 0; index < shorter.length - 1; index++) {
            expect(shorter[index], longer[index]);
          }
        }
      }
    });
  });

  group('편집·추가에 따른 변화', () {
    test('곡선 위에 점을 더해도 곡선이 거의 그대로', () {
      final basePoints = parabolaPoints(6);
      final baseCurve = TrajectoryCurve.fromPoints(basePoints);
      final middleTime = (basePoints[2].time + basePoints[3].time) ~/ 2;
      final extraPoint = TrajectoryPoint(
        time: middleTime,
        position: baseCurve.positionAt(middleTime)!,
      );
      final extendedCurve = TrajectoryCurve.fromPoints(<TrajectoryPoint>[
        ...basePoints,
        extraPoint,
      ]);
      expect(maximumSampleDeviation(baseCurve, extendedCurve), lessThan(0.01));
    });

    test('점을 조금 옮기면 곡선도 조금만 따라옴 (연속)', () {
      const moveDistance = 0.01;
      final basePoints = parabolaPoints(7);
      final baseCurve = TrajectoryCurve.fromPoints(basePoints);
      for (int movedIndex = 0; movedIndex < basePoints.length; movedIndex++) {
        final movedPoints = <TrajectoryPoint>[
          for (int index = 0; index < basePoints.length; index++)
            index == movedIndex
                ? TrajectoryPoint(
                    time: basePoints[index].time,
                    position:
                        basePoints[index].position +
                        const Offset(moveDistance, -moveDistance),
                  )
                : basePoints[index],
        ];
        final movedCurve = TrajectoryCurve.fromPoints(movedPoints);
        expect(
          maximumSampleDeviation(baseCurve, movedCurve),
          lessThan(moveDistance * 4),
          reason: 'moved point $movedIndex',
        );
      }
    });

    test('멀리 옮긴 점도 곡선은 꺾이지 않고 한쪽으로 휜 채 따라감', () {
      final basePoints = parabolaPoints(7);
      final movedPoints = <TrajectoryPoint>[
        ...basePoints.sublist(0, 3),
        pointAt(1000 + 120 * 3, 0.5, 0.05),
        ...basePoints.sublist(4),
      ];
      final sweep = sweepCurve(TrajectoryCurve.fromPoints(movedPoints));
      var signChangeCount = 0;
      var previousSign = 0;
      for (int index = 1; index < sweep.length - 1; index++) {
        final before = sweep[index] - sweep[index - 1];
        final after = sweep[index + 1] - sweep[index];
        final cross = before.dx * after.dy - before.dy * after.dx;
        if (cross.abs() < 1e-9) continue;
        final sign = cross > 0 ? 1 : -1;
        if (previousSign != 0 && sign != previousSign) signChangeCount++;
        previousSign = sign;
      }
      expect(signChangeCount, 0);
    });
  });

  group('이상 점 제외', () {
    test('곡선에서 크게 벗어난 점은 제외하고 나머지로 곡선을 만듦', () {
      final cleanPoints = parabolaPoints(9);
      final cleanCurve = TrajectoryCurve.fromPoints(cleanPoints);
      final noisyPoints = <TrajectoryPoint>[
        for (int index = 0; index < cleanPoints.length; index++)
          index == 5
              ? TrajectoryPoint(
                  time: cleanPoints[index].time,
                  position: cleanPoints[index].position + const Offset(-0.3, 0),
                )
              : cleanPoints[index],
      ];
      final rejectedCurve = TrajectoryCurve.fromPoints(
        noisyPoints,
        isOutlierRejectionEnabled: true,
      );
      final followingCurve = TrajectoryCurve.fromPoints(noisyPoints);
      expect(rejectedCurve.droppedPointCount, 1);
      expect(followingCurve.droppedPointCount, 0);
      expect(maximumSampleDeviation(cleanCurve, rejectedCurve), lessThan(0.02));
      // 직접 찍은 점(제외 꺼짐)은 그대로 따라감
      expect(
        maximumSampleDeviation(cleanCurve, followingCurve),
        greaterThan(maximumSampleDeviation(cleanCurve, rejectedCurve)),
      );
    });

    test('시작점은 이상 점으로 보아도 제외하지 않음', () {
      final points = parabolaPoints(9);
      final shiftedStart = <TrajectoryPoint>[
        TrajectoryPoint(
          time: points.first.time,
          position: points.first.position + const Offset(0.3, 0.3),
        ),
        ...points.sublist(1),
      ];
      final curve = TrajectoryCurve.fromPoints(
        shiftedStart,
        isOutlierRejectionEnabled: true,
      );
      expect(curve.startTime, points.first.time);
    });
  });

  group('모양 사례', () {
    test('속도가 크게 줄어드는 직선 점도 되돌아가지 않고 직선으로 이어짐', () {
      final curve = TrajectoryCurve.fromPoints(<TrajectoryPoint>[
        pointAt(0, 0.5, 0.9),
        pointAt(200, 0.5, 0.5),
        pointAt(1200, 0.5, 0.3),
      ]);
      var previousY = 2.0;
      for (int milliseconds = 0; milliseconds <= 1200; milliseconds += 10) {
        final position = curve.positionAt(Duration(milliseconds: milliseconds));
        expect(position!.dy, lessThanOrEqualTo(previousY + 1e-9));
        previousY = position.dy;
      }
    });

    test('들쭉날쭉한 관측 점도 매끈한 하나의 호가 됨 (꺾임 각 작음)', () {
      final curve = TrajectoryCurve.fromPoints(<TrajectoryPoint>[
        pointAt(0, 0.78, 0.61),
        pointAt(40, 0.70, 0.52),
        pointAt(80, 0.66, 0.58),
        pointAt(120, 0.58, 0.45),
        pointAt(160, 0.50, 0.50),
        pointAt(200, 0.42, 0.40),
        pointAt(240, 0.30, 0.43),
        pointAt(280, 0.18, 0.37),
      ]);
      final sweep = sweepCurve(curve);
      for (int index = 1; index < sweep.length - 1; index++) {
        final before = sweep[index] - sweep[index - 1];
        final after = sweep[index + 1] - sweep[index];
        final turning = math.atan2(
          before.dx * after.dy - before.dy * after.dx,
          before.dx * after.dx + before.dy * after.dy,
        );
        expect(turning.abs(), lessThan(0.1));
      }
    });
  });
}
