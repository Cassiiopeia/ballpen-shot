import 'dart:math' as math;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve_fitting.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_flight.dart';
import 'package:ballpen_shot/features/editor/application/perspective_landing_tail.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_flight_simulator.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_bend.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point_reshape.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_projectile_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_seen_split.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';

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
  final random = math.Random(randomSeed);
  final cases = <List<TrajectoryPoint>>[
    for (int index = 0; index < randomCaseCount; index++) randomPoints(random),
  ];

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

  // 오르던 관측 5점 + 자동 예측 꼬리(정점 y 0.2) 타구
  BallFlight predictedFlight() {
    final List<TrajectoryPoint> observed = <TrajectoryPoint>[
      for (int step = 0; step <= 4; step++)
        pointAt(step * 100, 0.4 + step * 0.015, 0.85 - step * 0.08),
    ];
    return BallFlight(
      points: <TrajectoryPoint>[
        ...observed,
        for (int step = 5; step <= 34; step++)
          pointAt(
            step * 100,
            0.4 + step * 0.015,
            0.2 + 0.33 * math.pow((step - 14) / 10, 2),
          ),
      ],
      impactTime: Duration.zero,
      isObservedTrack: true,
      extrapolatedTail: const TrajectoryExtrapolatedTail(
        start: Duration(milliseconds: 400),
        isLandingReached: true,
      ),
    );
  }

  // 오르던 관측 7점(0.6초까지) + 자동 예측 꼬리: 가로 등속, 세로 중력 포물선 (정점 y 0.2, 착지 y 0.8)
  BallFlight projectileFlight() => BallFlight(
    points: <TrajectoryPoint>[
      for (int step = 0; step <= 28; step++)
        pointAt(
          step * 100,
          0.4 + step * 0.012,
          0.2 + 0.0033 * math.pow(step - 14, 2),
        ),
    ],
    impactTime: Duration.zero,
    isObservedTrack: true,
    extrapolatedTail: const TrajectoryExtrapolatedTail(
      start: Duration(milliseconds: 600),
      isLandingReached: true,
    ),
  );

  /// 곡선 400칸 표본의 길이당 꺾임 (도/화면 비율) 최댓값
  double maximumCurvature(List<Offset> curve) {
    double maximum = 0;
    for (int index = 1; index < curve.length - 1; index++) {
      final Offset before = curve[index] - curve[index - 1];
      final Offset after = curve[index + 1] - curve[index];
      if (before.distance < 1e-9 || after.distance < 1e-9) continue;
      final double turn =
          (math.atan2(after.dy, after.dx) - math.atan2(before.dy, before.dx))
              .abs();
      final double degrees = math.min(turn, 2 * math.pi - turn) * 180 / math.pi;
      maximum = math.max(
        maximum,
        degrees / ((before.distance + after.distance) / 2),
      );
    }
    return maximum;
  }

  /// 하강이 자연스러운지 (#602, #625): 하강/상승 시간 1.0~3.5배(베지어로 옮긴 꼬리는 자동 예측 꼬리 시간을 길이 비례로 이어받음), 하강 최고 속도 <= 상승 최고 속도, 3도 이내로 곧은 구간이 하강 길이의 한도 이하
  void expectDescentLooksNatural(
    BallFlight flight,
    List<Offset> curve, {
    required double straightLimit,
    required String reason,
  }) {
    final List<TrajectoryPoint> points = flight.points;
    int apexIndex = 0;
    for (int index = 0; index < points.length; index++) {
      if (points[index].position.dy < points[apexIndex].position.dy) {
        apexIndex = index;
      }
    }
    final double ascentSeconds =
        (points[apexIndex].time - points.first.time).inMicroseconds / 1e6;
    final double descentSeconds =
        (points.last.time - points[apexIndex].time).inMicroseconds / 1e6;
    expect(
      descentSeconds / ascentSeconds,
      inInclusiveRange(1.0, 3.5),
      reason: '$reason 하강/상승 시간 ${descentSeconds / ascentSeconds}',
    );
    double ascentPeakSpeed = 0;
    double descentPeakSpeed = 0;
    for (int index = 1; index < points.length; index++) {
      final double speed =
          (points[index].position - points[index - 1].position).distance /
          ((points[index].time - points[index - 1].time).inMicroseconds / 1e6);
      if (index <= apexIndex) {
        ascentPeakSpeed = math.max(ascentPeakSpeed, speed);
      } else {
        descentPeakSpeed = math.max(descentPeakSpeed, speed);
      }
    }
    expect(
      descentPeakSpeed,
      lessThanOrEqualTo(ascentPeakSpeed),
      reason: '$reason 속도',
    );
    int curveApex = 0;
    for (int index = 0; index < curve.length; index++) {
      if (curve[index].dy < curve[curveApex].dy) curveApex = index;
    }
    double descentLength = 0;
    for (int index = curveApex + 1; index < curve.length; index++) {
      descentLength += (curve[index] - curve[index - 1]).distance;
    }
    double longestStraight = 0;
    for (int from = curveApex; from < curve.length - 2; from++) {
      double length = 0;
      double turnDegrees = 0;
      for (int to = from + 1; to < curve.length - 1; to++) {
        final Offset before = curve[to] - curve[to - 1];
        final Offset after = curve[to + 1] - curve[to];
        length += before.distance;
        final double turn =
            (math.atan2(after.dy, after.dx) - math.atan2(before.dy, before.dx))
                .abs();
        turnDegrees += math.min(turn, 2 * math.pi - turn) * 180 / math.pi;
        if (turnDegrees > 3) break;
      }
      longestStraight = math.max(longestStraight, length);
    }
    expect(
      longestStraight / descentLength,
      lessThan(straightLimit),
      reason: '$reason 곧은 구간',
    );
  }

  /// 하강 시간·속도가 자연스러운지 (#602, #625): 하강/상승 시간 1.8~3.5배, 정점 머무름(상승 최고 속도의 10% 미만으로 움직인 시간) 10% 이상,
  /// 하강 최고 속도 <= 상승 최고 속도의 절반, 후반은 더 빨라지지 않음 (원근으로 멀어짐)
  void expectDescentTiming(BallFlight flight, {required String reason}) {
    final List<TrajectoryPoint> points = flight.points;
    int apexIndex = 0;
    for (int index = 0; index < points.length; index++) {
      if (points[index].position.dy < points[apexIndex].position.dy) {
        apexIndex = index;
      }
    }
    double speedAt(int index) =>
        (points[index].position - points[index - 1].position).distance /
        ((points[index].time - points[index - 1].time).inMicroseconds / 1e6);
    final double ascentSeconds =
        (points[apexIndex].time - points.first.time).inMicroseconds / 1e6;
    final double descentSeconds =
        (points.last.time - points[apexIndex].time).inMicroseconds / 1e6;
    expect(
      descentSeconds / ascentSeconds,
      inInclusiveRange(1.8, 3.5),
      reason: '$reason 하강/상승 시간 ${descentSeconds / ascentSeconds}',
    );
    double ascentPeak = 0;
    double descentPeak = 0;
    double hangSeconds = 0;
    for (int index = 1; index < points.length; index++) {
      if (index <= apexIndex) ascentPeak = math.max(ascentPeak, speedAt(index));
    }
    for (int index = 1; index < points.length; index++) {
      if (index > apexIndex) {
        descentPeak = math.max(descentPeak, speedAt(index));
      }
      if (speedAt(index) < ascentPeak * 0.1) {
        hangSeconds +=
            (points[index].time - points[index - 1].time).inMicroseconds / 1e6;
      }
    }
    final double flightSeconds = ascentSeconds + descentSeconds;
    expect(
      hangSeconds / flightSeconds,
      greaterThanOrEqualTo(0.1),
      reason: '$reason 정점 머무름 ${hangSeconds / flightSeconds}',
    );
    expect(
      descentPeak,
      lessThanOrEqualTo(ascentPeak * 0.5),
      reason: '$reason 하강 최고 속도 $descentPeak 상승 $ascentPeak',
    );
    // 하강 구간을 넷으로 나눈 평균 속도: 마지막 구간 <= 셋째 구간 x 1.15
    // (옆으로 되돌아가는 착지는 가로 방향이 바뀌며 조금 빨라짐), 세로 낙하 속도는 마지막 구간 <= 셋째 구간 x 1.02
    final int descentCount = points.length - 1 - apexIndex;
    final List<double> quarterSpeeds = <double>[
      for (int quarter = 0; quarter < 4; quarter++)
        () {
          final int from = apexIndex + 1 + descentCount * quarter ~/ 4;
          final int to = apexIndex + 1 + descentCount * (quarter + 1) ~/ 4;
          double total = 0;
          for (int index = from; index < math.max(to, from + 1); index++) {
            total += speedAt(math.min(index, points.length - 1));
          }
          return total / math.max(to - from, 1);
        }(),
    ];
    double verticalSpeedBetween(int from, int to) =>
        (points[to].position.dy - points[from].position.dy) /
        ((points[to].time - points[from].time).inMicroseconds / 1e6);
    final int lastQuarterStart = apexIndex + descentCount * 3 ~/ 4;
    final int thirdQuarterStart = apexIndex + descentCount * 2 ~/ 4;
    expect(
      verticalSpeedBetween(lastQuarterStart, points.length - 1),
      lessThanOrEqualTo(
        verticalSpeedBetween(thirdQuarterStart, lastQuarterStart) * 1.02,
      ),
      reason: '$reason 세로 낙하 가속 없음',
    );
    expect(
      quarterSpeeds[3],
      lessThanOrEqualTo(quarterSpeeds[2] * 1.15),
      reason: '$reason 후반 가속 없음 $quarterSpeeds',
    );
  }

  /// 꺾는 방향이 바뀐 횟수 (S자면 1 이상, 1도 아래 흔들림 제외)
  int countCurvatureSignChanges(List<Offset> curve) {
    final List<Offset> spaced = <Offset>[curve.first];
    for (final Offset position in curve) {
      if ((position - spaced.last).distance > 0.008) spaced.add(position);
    }
    int changes = 0;
    double previousSign = 0;
    for (int index = 1; index < spaced.length - 1; index++) {
      final Offset before = spaced[index] - spaced[index - 1];
      final Offset after = spaced[index + 1] - spaced[index];
      final double degrees =
          math.atan2(
            before.dx * after.dy - before.dy * after.dx,
            before.dx * after.dx + before.dy * after.dy,
          ) *
          180 /
          math.pi;
      if (degrees.abs() < 1) continue;
      if (previousSign != 0 && degrees.sign != previousSign) changes++;
      previousSign = degrees.sign;
    }
    return changes;
  }

  /// 꼬리(시작 점 포함)의 방향 전환 횟수, 위 > 아래 순서 확인
  int countVerticalTurns(List<Offset> positions) {
    int turnCount = 0;
    for (int index = 2; index < positions.length; index++) {
      final double before = positions[index - 1].dy - positions[index - 2].dy;
      final double after = positions[index].dy - positions[index - 1].dy;
      if (before * after < 0) {
        expect(before, lessThan(0));
        turnCount++;
      }
    }
    return turnCount;
  }

  testRows('공다운 모양 표: 정점 1개, 루프 없음, 필드 모양, 물리 비행 일관', <String, void Function()>{
    '착지를 조금씩 끌면(#555) 선도 조금씩 변함, 착지 가로를 지나치지 않음, 위에서 내려와 닿음, 같은 높이면 같은 시각에 닿음':
        () {
          final BallFlight base = predictedFlight();
          final Offset landing = base.points.last.position;
          // 제자리에 가까운 끌기는 지금 선 그대로
          final BallFlight nudged = TrajectoryLandingBend.moveLanding(
            base,
            landing + const Offset(0.001, -0.001),
          );
          for (int index = 0; index < base.points.length; index++) {
            expect(
              (nudged.points[index].position - base.points[index].position)
                  .distance,
              lessThan(0.01),
            );
          }
          const double step = 0.02;
          final Map<(int, int), List<Offset>> curves =
              <(int, int), List<Offset>>{};
          for (int row = -6; row <= 4; row++) {
            for (int column = -5; column <= 5; column++) {
              final Offset target = landing + Offset(column * step, row * step);
              final BallFlight moved = TrajectoryLandingBend.moveLanding(
                base,
                target,
              );
              final List<Offset> curve = <Offset>[
                for (int sample = 0; sample <= 40; sample++)
                  moved.curve.positionAtProgress(sample / 40),
              ];
              final String reason = '$column, $row';
              // 보이는 구간은 별도 데이터: 관측 점 그대로, 저장한 관측 선은 어디로 끌어도 같음
              expect(moved.points.take(5), base.points.take(5), reason: reason);
              if (target != landing) {
                expect(
                  moved.extrapolatedTail!.seenLine,
                  nudged.extrapolatedTail!.seenLine,
                  reason: reason,
                );
              }
              expect((curve.last - target).distance, lessThan(0.01));
              expect(curve.last.dy, greaterThan(curve[38].dy), reason: reason);
              expect(
                curve.map((Offset position) => position.dx).reduce(math.max),
                lessThan(target.dx + 0.005),
                reason: reason,
              );
              for (final (int, int) neighbor in <(int, int)>[
                (column - 1, row),
                (column, row - 1),
              ]) {
                final List<Offset>? other = curves[neighbor];
                if (other == null) continue;
                for (int sample = 0; sample < curve.length; sample++) {
                  expect(
                    (curve[sample] - other[sample]).distance,
                    lessThan(step * 3),
                    reason: reason,
                  );
                }
              }
              curves[(column, row)] = curve;
            }
          }
          // 관측 선 끝에서 닿을 수 없는 착지(더 높이, 뒤로): 착지는 끈 자리 그대로, 그리는 비율만 줄어듦
          for (final Offset far in const <Offset>[
            Offset(0, -0.3),
            Offset(0.3, 0),
            Offset(0.3, -0.2),
          ]) {
            final BallFlight moved = TrajectoryLandingBend.moveLanding(
              base,
              landing + far,
            );
            expect(
              (moved.curve.positionAtProgress(1) - (landing + far)).distance,
              lessThan(0.01),
              reason: '$far',
            );
            expect(moved.points.take(5), base.points.take(5));
            expect(
              moved.extrapolatedTail!.seenLine,
              nudged.extrapolatedTail!.seenLine,
            );
          }
          // 평평하게 날던 관측 선: 앞 아래는 전부, 위·뒤 착지는 갈라지는 자리를 앞으로
          final List<Offset> flatLine = <Offset>[
            for (int index = 0; index <= 20; index++)
              Offset(
                0.8 - index * 0.03,
                0.4 + 0.3 * math.pow(1 - index / 20, 4).toDouble(),
              ),
          ];
          double ratioTo(Offset target) =>
              TrajectorySeenSplit.toRatio(flatLine, target);
          expect(ratioTo(const Offset(0.05, 0.5)), 1);
          expect(ratioTo(const Offset(0.05, 0.25)), lessThan(1));
          expect(ratioTo(const Offset(0.4, 0.41)), lessThan(1));
          Duration landingTime(double horizontalShift) =>
              TrajectoryLandingBend.moveLanding(
                base,
                landing + Offset(horizontalShift, 0),
              ).points.last.time;
          // 닿는 시각은 낙차(중력)로 정해짐: 가로로 멀어도 같은 높이면 같은 시각 (#602)
          expect(
            landingTime(0.1).inMilliseconds,
            closeTo(landingTime(-0.1).inMilliseconds, 2),
          );
        },
    '영상 끝이 공중인 타구도 착지를 옮겨 꼬리를 붙이면 정점이 꺾이지 않음(#602): 정점 높이 유지, 이음새 접선 연속': () {
      // 관측만 있는 타구: 정점(스텝 14)을 막 지난 스텝 17까지, 꺾임 기준은 원래 정점
      final double originalCurvature = maximumCurvature(<Offset>[
        for (int step = 0; step <= 400; step++)
          projectileFlight().curve.positionAtProgress(step / 400),
      ]);
      final BallFlight observedOnly = BallFlight(
        points: projectileFlight().points.take(18).toList(),
        impactTime: Duration.zero,
        isObservedTrack: true,
      );
      for (final Offset landing in const <Offset>[
        Offset(0.75, 0.8),
        Offset(0.62, 0.7),
      ]) {
        final BallFlight moved = TrajectoryLandingBend.moveLanding(
          observedOnly,
          landing,
        );
        final List<Offset> curve = <Offset>[
          for (int step = 0; step <= 400; step++)
            moved.curve.positionAtProgress(step / 400),
        ];
        expect(
          curve.map((Offset position) => position.dy).reduce(math.min),
          closeTo(0.2, 0.01),
          reason: '$landing',
        );
        expect(
          maximumCurvature(curve),
          lessThan(originalCurvature * 2.5),
          reason: '$landing',
        );
        expect(moved.points.last.position, landing);
      }
    },
    '공중에서 나무 등에 부딪혀 튄 관측 점은 착지를 옮겨도 날카롭게 남음(#602): 관측 점 그대로, 부딪힌 자리 꺾임 유지, 튄 뒤 방향으로 이어짐':
        () {
          // 오르며 오른쪽으로 가다(스텝 0~9) 스텝 9에서 왼쪽 아래로 튐(스텝 10~15)
          final BallFlight bounced = BallFlight(
            points: <TrajectoryPoint>[
              for (int step = 0; step <= 9; step++)
                pointAt(step * 80, 0.3 + step * 0.03, 0.8 - step * 0.05),
              for (int step = 10; step <= 15; step++)
                pointAt(
                  step * 80,
                  0.3 + 9 * 0.03 - (step - 9) * 0.03,
                  0.8 - 9 * 0.05 + (step - 9) * 0.02,
                ),
            ],
            impactTime: Duration.zero,
            isObservedTrack: true,
          );
          final Offset bouncePoint = bounced.points[9].position;
          for (final Offset landing in const <Offset>[
            Offset(0.2, 0.9),
            Offset(0.05, 0.7),
          ]) {
            final BallFlight moved = TrajectoryLandingBend.moveLanding(
              bounced,
              landing,
            );
            expect(
              moved.points.take(bounced.points.length),
              bounced.points,
              reason: '$landing 관측 점',
            );
            final List<Offset> curve = <Offset>[
              for (int step = 0; step <= 600; step++)
                moved.curve.positionAtProgress(step / 600),
            ];
            int bounceIndex = 0;
            for (int index = 0; index < curve.length; index++) {
              if ((curve[index] - bouncePoint).distance <
                  (curve[bounceIndex] - bouncePoint).distance) {
                bounceIndex = index;
              }
            }
            // 부딪힌 자리 앞뒤 방향이 60도 넘게 꺾임 (포물선으로 펴지지 않음)
            final Offset before =
                curve[bounceIndex] - curve[math.max(0, bounceIndex - 6)];
            final Offset after = curve[bounceIndex + 6] - curve[bounceIndex];
            final double turnDegrees =
                math.acos(
                  ((before.dx * after.dx + before.dy * after.dy) /
                          (before.distance * after.distance))
                      .clamp(-1.0, 1.0),
                ) *
                180 /
                math.pi;
            expect(turnDegrees, greaterThan(60), reason: '$landing 부딪힘');
            expect(moved.points.last.position, landing);
          }
        },
    '예측 꼬리는 관측 끝에서 위치·속도·가속도가 이어짐(#602): 어느 착지로 옮겨도 이음새에서 가속도 점프 한도 안': () {
      final List<TrajectoryPoint> observed = projectileFlight().points
          .take(8)
          .toList();
      final Offset start = observed.last.position;
      // 관측 끝의 실제 속도·가속도 (화면 비율/초): 세로 속도 -0.462, 중력 2 x 0.0033 / 0.1^2 = 0.66, 가로 등속 0.12
      const double gravity = 0.66;
      for (final Offset landing in const <Offset>[
        Offset(0.8, 0.8),
        Offset(0.5, 0.7),
        Offset(0.45, 0.9),
      ]) {
        final TrajectoryProjectileTail? tail = TrajectoryProjectileTail.fit(
          observed: observed,
          shape: const <TrajectoryPoint>[],
          start: start,
          landing: landing,
        );
        expect(tail, isNotNull, reason: '$landing');
        final double step = 0.01 / tail!.durationSeconds;
        final Offset first = tail.positionAt(step);
        final Offset second = tail.positionAt(2 * step);
        final Offset velocity = (first - start) / 0.01;
        final Offset acceleration = (second - first * 2 + start) / 0.0001;
        expect(velocity.dx, closeTo(0.12, 0.05), reason: '$landing 가로 속도');
        expect(velocity.dy, closeTo(-0.462, 0.08), reason: '$landing 세로 속도');
        expect(
          acceleration.dy,
          closeTo(gravity, gravity * 0.25),
          reason: '$landing 세로 가속도',
        );
        expect(
          acceleration.dx.abs(),
          lessThan(gravity * 0.3),
          reason: '$landing 가로 가속도',
        );
      }
    },
    '하강 시간·속도(#602): 실제 영상 모양 두 개 x 착지 4곳 모두 하강/상승 1.8~3.5배, 정점 머무름 10% 이상, 하강 최고 속도는 상승의 절반 이하, 후반은 빨라지지 않음 (#625)':
        () {
          // rB: 실제 영상(jp_1127_091902) 관측 17점 (정점 1.3초, 끝이 정점 직후), rA: 곧게 올라 정점 직전에서 끝
          const List<(int, double, double)> realRiseThenApex =
              <(int, double, double)>[
                (0, 0.6889, 0.5771),
                (100, 0.7148, 0.3370),
                (200, 0.7250, 0.2422),
                (300, 0.7306, 0.1917),
                (400, 0.7352, 0.1609),
                (500, 0.7389, 0.1396),
                (600, 0.7426, 0.1250),
                (700, 0.7463, 0.1146),
                (800, 0.7491, 0.1068),
                (900, 0.7528, 0.1010),
                (1000, 0.7556, 0.0974),
                (1100, 0.7593, 0.0948),
                (1200, 0.7620, 0.0938),
                (1300, 0.7648, 0.0932),
                (1400, 0.7685, 0.0938),
                (1500, 0.7713, 0.0948),
                (1566, 0.7731, 0.0958),
              ];
          final Map<String, (List<TrajectoryPoint>, Offset, List<Offset>)>
          shots = <String, (List<TrajectoryPoint>, Offset, List<Offset>)>{
            'rB': (
              <TrajectoryPoint>[
                for (final (int, double, double) row in realRiseThenApex)
                  pointAt(row.$1, row.$2, row.$3),
              ],
              const Offset(0.9, 0.4),
              const <Offset>[
                Offset(-0.12, 0),
                Offset(0.15, 0),
                Offset(0.06, 0.08),
                Offset(-0.05, -0.12),
              ],
            ),
            'rA': (
              <TrajectoryPoint>[
                for (int step = 0; step <= 16; step++)
                  pointAt(
                    step * 100,
                    0.3,
                    0.3 +
                        0.42 *
                            math.pow(
                              math.max(1.0e-9, 1 - step * 100 / 1500),
                              8,
                            ) +
                        0.3 *
                            math.pow(math.max(0, step * 100 - 1500) / 1000, 2),
                  ),
              ],
              const Offset(0.3, 0.62),
              const <Offset>[
                Offset(-0.12, 0),
                Offset(0.15, 0),
                Offset(0.06, 0.08),
                Offset(-0.05, -0.12),
              ],
            ),
          };
          for (final entry in shots.entries) {
            final BallFlight observedOnly = BallFlight(
              points: entry.value.$1,
              impactTime: Duration.zero,
              isObservedTrack: true,
            );
            for (final Offset move in entry.value.$3) {
              final String reason = '${entry.key} $move';
              final BallFlight moved = TrajectoryLandingBend.moveLanding(
                observedOnly,
                entry.value.$2 + move,
              );
              expectDescentTiming(moved, reason: reason);
            }
          }
        },
    '옆에서 본 타구(#625): 착지를 크게 아래·옆으로 옮겨도 S자 없음(곡률 부호 변화 0회)': () {
      for (final double speedX in <double>[0.08, 0.15, 0.25]) {
        // 관측 0.6초까지, 정점 1.4초
        final BallFlight base = BallFlight(
          points: <TrajectoryPoint>[
            for (int step = 0; step <= 6; step++)
              pointAt(
                step * 100,
                0.08 + speedX * step / 10,
                0.75 - 0.07 * step + 0.0025 * step * step,
              ),
          ],
          impactTime: Duration.zero,
          isObservedTrack: true,
        );
        for (double x = 0.2; x <= 0.96; x += 0.1) {
          for (double y = 0.4; y <= 0.96; y += 0.1) {
            final BallFlight moved = TrajectoryLandingBend.moveLanding(
              base,
              Offset(x, y),
            );
            expect(
              countCurvatureSignChanges(<Offset>[
                for (int sample = 0; sample <= 600; sample++)
                  moved.curve.positionAtProgress(sample / 600),
              ]),
              0,
              reason: '$speedX ($x, $y)',
            );
          }
        }
      }
    },
    '실영상 7점(삼성 HLG, #625): 착지를 어디로 옮겨도 이음새에서 진행 방향 그대로, S자 없음': () {
      // 360x640 분석 좌표: 정지 공 뒤 거의 수직 상승, 왼쪽으로 조금 기움
      const List<(int, double, double)> rows = <(int, double, double)>[
        (4966, 237.3, 544.1),
        (5000, 230, 323),
        (5033, 228, 297),
        (5067, 227, 280),
        (5133, 225, 256),
        (5167, 225, 249),
        (5267, 224, 231),
        (5400, 223, 216),
      ];
      final BallFlight base = BallFlight(
        points: <TrajectoryPoint>[
          for (final (int time, double x, double y) in rows)
            pointAt(time, x / 360, y / 640),
        ],
        impactTime: const Duration(milliseconds: 4966),
        isObservedTrack: true,
      );
      for (final Offset landing in const <Offset>[
        Offset(0.9, 0.72),
        Offset(0.75, 0.6),
        Offset(0.4, 0.7),
      ]) {
        final BallFlight moved = TrajectoryLandingBend.moveLanding(
          base,
          landing,
        );
        final double from = moved.curve.progressAt(
          const Duration(milliseconds: 5400),
        );
        final List<Offset> tail = <Offset>[
          for (int sample = 0; sample <= 600; sample++)
            moved.curve.positionAtProgress(from + (1 - from) * sample / 600),
        ];
        expect(countCurvatureSignChanges(tail), 0, reason: '$landing');
        // 이음새에서 관측 진행(위·왼쪽)을 이어 감
        expect(tail[20].dx, lessThanOrEqualTo(tail.first.dx + 0.001));
      }
    },
    '착지를 옮겨도 정점이 꺾이지 않음(#602): 이음새 접선 연속, 정점 꺾임 한도(옆으로 되돌아가는 왼쪽은 완화), 하강/상승 시간 1.0~3.5배, 하강 최고 속도는 상승 이하, 길게 곧은 구간 없음':
        () {
          final BallFlight base = projectileFlight();
          final Offset landing = base.points.last.position;
          List<Offset> sample(BallFlight flight) => <Offset>[
            for (int step = 0; step <= 400; step++)
              flight.curve.positionAtProgress(step / 400),
          ];
          final double originalCurvature = maximumCurvature(sample(base));
          // 옮김, 꺾임 한도 배율, 곧은 구간 한도 (공이 가로로 되돌아가는 왼쪽은 정점이 더 좁아 완화)
          const Map<
            String,
            ({Offset move, double curvatureLimit, double straightLimit})
          >
          moves =
              <
                String,
                ({Offset move, double curvatureLimit, double straightLimit})
              >{
                '조금': (
                  move: Offset(0.02, -0.02),
                  curvatureLimit: 2.5,
                  straightLimit: 0.5,
                ),
                '멀리 오른쪽': (
                  move: Offset(0.25, 0),
                  curvatureLimit: 2.5,
                  straightLimit: 0.5,
                ),
                '오른쪽 아래': (
                  move: Offset(0.1, 0.05),
                  curvatureLimit: 2.5,
                  straightLimit: 0.5,
                ),
                '왼쪽': (
                  move: Offset(-0.2, 0),
                  curvatureLimit: 12,
                  straightLimit: 0.85,
                ),
                '가깝게 위': (
                  move: Offset(-0.1, -0.1),
                  curvatureLimit: 4,
                  straightLimit: 0.75,
                ),
              };
          for (final entry in moves.entries) {
            final move = (key: entry.key, value: entry.value.move);
            final BallFlight moved = TrajectoryLandingBend.moveLanding(
              base,
              landing + move.value,
            );
            final List<Offset> curve = sample(moved);
            expect(
              maximumCurvature(curve),
              lessThan(originalCurvature * entry.value.curvatureLimit),
              reason: move.key,
            );
            expectDescentLooksNatural(
              moved,
              curve,
              straightLimit: entry.value.straightLimit,
              reason: move.key,
            );
            // 이음새(관측 끝) 앞뒤 접선이 4도 안에서 이어짐
            final Offset joint = base.points[6].position;
            int jointIndex = 0;
            for (int index = 0; index < curve.length; index++) {
              if ((curve[index] - joint).distance <
                  (curve[jointIndex] - joint).distance) {
                jointIndex = index;
              }
            }
            final Offset before = curve[jointIndex] - curve[jointIndex - 8];
            final Offset after = curve[jointIndex + 8] - curve[jointIndex];
            final double jointTurn = math.acos(
              ((before.dx * after.dx + before.dy * after.dy) /
                      (before.distance * after.distance))
                  .clamp(-1.0, 1.0),
            );
            expect(jointTurn * 180 / math.pi, lessThan(4), reason: move.key);
            // 정점은 원래 높이 (중력 포물선이 정함)
            expect(
              curve.map((Offset position) => position.dy).reduce(math.min),
              closeTo(0.2, 0.01),
              reason: move.key,
            );
            // 정점 뒤 같은 시간 간격의 세로 이동량이 10% 넘게 줄지 않음
            final TrajectoryPoint apex = moved.points.reduce(
              (TrajectoryPoint highest, TrajectoryPoint point) =>
                  point.position.dy < highest.position.dy ? point : highest,
            );
            final List<TrajectoryPoint> descent = <TrajectoryPoint>[
              for (final TrajectoryPoint point in moved.points)
                if (point.time >= apex.time) point,
            ];
            double? previousSpeed;
            for (int index = 1; index < descent.length; index++) {
              if (descent[index - 1].position.dy < 0.25) continue;
              final double speed =
                  (descent[index].position.dy -
                      descent[index - 1].position.dy) /
                  (descent[index].time - descent[index - 1].time)
                      .inMicroseconds;
              if (previousSpeed != null) {
                expect(
                  speed,
                  greaterThan(previousSpeed * 0.9),
                  reason: move.key,
                );
              }
              previousSpeed = speed;
            }
          }
        },
    '착지를 어디로 끌어도(#371) 관측 점 그대로, 정점 1개, 바늘 꺾임 없음, 내려올수록 빨라짐': () {
      final BallFlight base = predictedFlight();
      const Map<String, Offset> landings = <String, Offset>{
        '발밑': Offset(0.45, 0.97),
        '화면 위쪽': Offset(0.7, 0.04),
        '시작 반대편': Offset(0.05, 0.7),
        '오르는 선 옆': Offset(0.5, 0.55),
        '시작 바로 아래': Offset(0.46, 0.9),
        '화면 오른쪽 끝': Offset(0.99, 0.6),
      };
      for (final MapEntry<String, Offset> landing in landings.entries) {
        final BallFlight moved = TrajectoryLandingBend.moveLanding(
          base,
          landing.value,
        );
        expect(moved.points.take(5), base.points.take(5), reason: landing.key);
        expect(
          (moved.points.last.position - landing.value).distance,
          lessThan(1e-9),
          reason: landing.key,
        );
        final List<Offset> tail = <Offset>[
          for (final TrajectoryPoint point in moved.points.skip(4))
            point.position,
        ];
        expect(countVerticalTurns(tail), 1, reason: landing.key);
        // 점 사이 방향 변화 100도 미만 (바늘 끝은 180도에 가까움), 정점에서 매달려 점이 거의 겹친 구간(0.004 미만)은 방향을 못 재므로 제외
        for (int index = 2; index < tail.length; index++) {
          final Offset before = tail[index - 1] - tail[index - 2];
          final Offset after = tail[index] - tail[index - 1];
          if (before.distance < 0.004 || after.distance < 0.004) continue;
          double turn = (after.direction - before.direction).abs();
          if (turn > math.pi) turn = 2 * math.pi - turn;
          expect(
            turn,
            lessThan(math.pi * 5 / 9),
            reason: '${landing.key} $index',
          );
        }
        // 좌우는 되돌아가더라도 한 번
        int horizontalTurnCount = 0;
        for (int index = 2; index < tail.length; index++) {
          if ((tail[index - 1].dx - tail[index - 2].dx) *
                  (tail[index].dx - tail[index - 1].dx) <
              -1e-12) {
            horizontalTurnCount++;
          }
        }
        expect(horizontalTurnCount, lessThanOrEqualTo(1), reason: landing.key);
        // 마지막 구간 세로 속도 > 정점 바로 뒤
        final int apex = tail.indexOf(
          tail.reduce((Offset a, Offset b) => a.dy < b.dy ? a : b),
        );
        expect(
          tail.last.dy - tail[tail.length - 2].dy,
          greaterThan(tail[apex + 1].dy - tail[apex].dy),
          reason: landing.key,
        );
      }
    },
    '착지 편집 3D 꼬리: 엔진 하강 시간, 착지 정확, 상승 선 그대로, 끝에서 빨라지지 않음 (#625)': () {
      // 피칭 웨지 투어 평균 비행을 세로 영상(1080x1920)에 투영, 화면 정점 직전까지만 관측
      const double width = 1080;
      const double height = 1920;
      final PerspectiveFlight truth = PerspectiveFlight(
        ballPoint: (timeSeconds: 1.0, x: 540, y: 1500),
        launchTimeSeconds: 1.0,
        speedMetersPerSecond: 45.6,
        elevationRadians: 24.2 * math.pi / 180,
        headingRadians: 0.03,
        backspinRpm: 9304,
        sideLiftRatio: 0.05,
        horizonY: 900,
        focalLengthPixels: 1.3 * 1080,
        cameraHeightMeters: 1.3,
        frameWidth: width,
      );
      TrajectoryPoint stored(double seconds) {
        final ({double x, double y}) pixel = truth.positionAt(seconds)!;
        return TrajectoryPoint(
          time: Duration(microseconds: (seconds * 1e6).round()),
          position: Offset(pixel.x / width, pixel.y / height),
        );
      }

      final BallFlight observed = BallFlight(
        points: <TrajectoryPoint>[
          const TrajectoryPoint(
            time: Duration(seconds: 1),
            position: Offset(540 / width, 1500 / height),
          ),
          for (int frame = 2; frame <= 38; frame++) stored(1 + frame / 30),
        ],
        impactTime: const Duration(seconds: 1),
        isObservedTrack: true,
      );
      final double landingSeconds = truth.landingTimeSeconds - 1e-6;
      final Offset landing = stored(landingSeconds).position;
      final BallFlight moved = TrajectoryLandingBend.moveLanding(
        observed,
        landing,
        buildPhysicalTail: (BallFlight flight, Offset storedLanding) =>
            PerspectiveLandingTail.toTailPoints(
              flight,
              storedLanding,
              videoAspectRatio: width / height,
            ),
      );
      expect((moved.points.last.position - landing).distance, lessThan(1e-6));
      // 착지 시각 = 엔진 (영상 끝으로 줄이지 않음)
      expect(
        TrajectoryCurveFitting.toSeconds(moved.points.last.time),
        closeTo(landingSeconds, 0.15),
      );
      // 관측 점·보이는 상승 선 그대로
      expect(moved.points.take(observed.points.length), observed.points);
      // 선 모양은 0.0005 안, 공 머리는 저장 관측 선 표본 간격(96칸) 반 안
      final List<Offset> movedLine = <Offset>[
        for (int sample = 0; sample <= 4000; sample++)
          moved.curve.positionAtProgress(sample / 4000),
      ];
      for (final TrajectoryPoint point in observed.points) {
        final Offset before = observed.curve.positionAt(point.time)!;
        expect(
          movedLine
              .map((Offset position) => (position - before).distance)
              .reduce(math.min),
          lessThan(0.0005),
        );
        expect(
          (moved.curve.positionAt(point.time)! - before).distance,
          lessThan(0.004),
        );
      }
      // 화면 속도: 착지 직전 0.3초 평균 <= 하강 중간의 1.6배 (원근으로 느려짐, 엔진 1.3배)
      double speedBetween(double from, double to) =>
          (moved.curve.positionAt(Duration(microseconds: (to * 1e6).round()))! -
                  moved.curve.positionAt(
                    Duration(microseconds: (from * 1e6).round()),
                  )!)
              .distance /
          (to - from);
      final double middle = (2.3 + landingSeconds) / 2;
      expect(
        speedBetween(landingSeconds - 0.3, landingSeconds - 0.01),
        lessThan(speedBetween(middle - 0.15, middle + 0.15) * 1.6),
      );
    },
    '중간 점 끌기(#645): 끈 점은 손가락 자리, 발사·착지 점 고정, 이웃 점이 따라가 바늘 꺾임 없음': () {
      final List<TrajectoryPoint> points = predictedFlight().points;
      final Offset target = points[2].position - const Offset(0, 0.1);
      final List<TrajectoryPoint> moved = TrajectoryPointReshape.move(
        points,
        2,
        target,
      );
      expect(moved[2].position, target);
      expect(moved.first.position, points.first.position);
      expect(moved.last.position, points.last.position);
      expect(moved[1].position.dy, lessThan(points[1].position.dy));
      expect(moved[3].position.dy, lessThan(points[3].position.dy));
    },
    '2D 대체 꼬리: 정점 뒤 화면 속도가 늘지 않고 하강이 상승보다 김 (#625)': () {
      final List<TrajectoryPoint> rising = projectileFlight().points
          .take(8)
          .toList();
      for (final Offset landing in const <Offset>[
        Offset(0.75, 0.8),
        Offset(0.6, 0.75),
      ]) {
        final TrajectoryProjectileTail tail = TrajectoryProjectileTail.fit(
          observed: rising,
          shape: const <TrajectoryPoint>[],
          start: rising.last.position,
          landing: landing,
        )!;
        const int stepCount = 200;
        final List<Offset> path = <Offset>[
          for (int step = 0; step <= stepCount; step++)
            tail.positionAt(step / stepCount),
        ];
        int apexIndex = 0;
        for (int index = 1; index <= stepCount; index++) {
          if (path[index].dy < path[apexIndex].dy) apexIndex = index;
        }
        final double apexSeconds = tail.durationSeconds * apexIndex / stepCount;
        final double ascentSeconds = 0.7 + apexSeconds; // 관측 0.7초 + 관측 끝 > 정점
        expect(
          tail.durationSeconds - apexSeconds,
          greaterThan(2 * ascentSeconds),
          reason: '$landing',
        );
        // 하강 뒤쪽 60%: 구간 속도가 앞 구간보다 2% 넘게 빨라지지 않음
        final int cruiseIndex =
            apexIndex + ((stepCount - apexIndex) * 0.4).round();
        for (int index = cruiseIndex + 2; index <= stepCount; index++) {
          expect(
            (path[index] - path[index - 1]).distance,
            lessThanOrEqualTo(
              (path[index - 1] - path[index - 2]).distance * 1.02 + 1e-9,
            ),
            reason: '$landing $index',
          );
        }
      }
    },
    '좌우 방향 반전 없음, 정점은 최대 1개이고 오른 뒤 내려옴': () {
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
    },
    '루프·자기 교차가 없음': () {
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
    },
    '시각 t까지 그린 길이는 정점을 지나는 중에도 앞부분이 그대로': () {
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
    },
    '깨끗한 점: 정점 1개의 단일 포물선, 점에 가깝게 지남': () {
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
    },
    '점에 잡음이 있어도 같은 모양 (곡선이 깨끗한 곡선 근처)': () {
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
    },
    '정점이 두 번 생기는 관측(올랐다 내렸다 다시 오름)도 정점 1개 포물선으로': () {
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
    },
    '시뮬레이션 비행의 앞쪽 점으로 피팅해도 그 점 근처를 지나고 정점 1개': () {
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
    },
    '자동 타구의 점 2개(시작·직접 찍은 착지)는 착지를 옮겨도 점이 늘지 않음 (#653)': () {
      final BallFlight moved = TrajectoryLandingBend.moveLanding(
        BallFlight(
          impactTime: Duration.zero,
          points: const <TrajectoryPoint>[
            TrajectoryPoint(time: Duration.zero, position: Offset(0.5, 0.8)),
            TrajectoryPoint(
              time: Duration(seconds: 1),
              position: Offset(0.55, 0.3),
            ),
          ],
        ),
        const Offset(0.7, 0.4),
      );
      expect(moved.points.length, 2);
      expect(moved.points.last.position, const Offset(0.7, 0.4));
    },
  });
}
