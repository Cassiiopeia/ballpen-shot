import 'dart:math' as math;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';

TrajectoryPoint pointAt(int milliseconds, double x, double y) =>
    TrajectoryPoint(
      time: Duration(milliseconds: milliseconds),
      position: Offset(x, y),
    );

void expectOffsetCloseTo(Offset actual, Offset expected) {
  expect(actual.dx, closeTo(expected.dx, 1e-9));
  expect(actual.dy, closeTo(expected.dy, 1e-9));
}

void main() {
  // 시간 간격이 고르지 않은 4점 (구간 길이 100ms, 400ms, 500ms)
  final points = <TrajectoryPoint>[
    pointAt(1000, 0.1, 0.8),
    pointAt(1100, 0.3, 0.4),
    pointAt(1500, 0.6, 0.2),
    pointAt(2000, 0.9, 0.7),
  ];
  final curve = TrajectoryCurve.fromPoints(points);
  const samplesPerSpan = TrajectoryCurve.samplesPerSpan;

  group('표본 보간', () {
    test('구간당 24칸, 점 4개는 하나의 곡선이 점 근처를 지남', () {
      expect(curve.samples.length, (points.length - 1) * samplesPerSpan + 1);
      for (final point in points) {
        final nearestSampleDistance = curve.samples
            .map((sample) => (sample - point.position).distance)
            .reduce(math.min);
        expect(nearestSampleDistance, lessThan(0.05));
      }
    });

    test('점 3개 이하는 찍은 점을 정확히 지남', () {
      final threePointCurve = TrajectoryCurve.fromPoints(points.sublist(0, 3));
      for (final point in points.sublist(0, 3)) {
        expectOffsetCloseTo(
          threePointCurve.positionAt(point.time)!,
          point.position,
        );
      }
    });

    test('모든 표본이 유한하고 이웃 표본 간격이 급격히 튀지 않음', () {
      for (var index = 1; index < curve.samples.length; index++) {
        expect(curve.samples[index].isFinite, isTrue);
        expect(
          (curve.samples[index] - curve.samples[index - 1]).distance,
          lessThan(0.05),
        );
      }
    });

    test('점 0개는 empty', () {
      final emptyCurve = TrajectoryCurve.fromPoints(const <TrajectoryPoint>[]);
      expect(emptyCurve.isEmpty, isTrue);
      expect(emptyCurve.samples, isEmpty);
      expect(emptyCurve.progressAt(const Duration(seconds: 1)), 0);
      expect(emptyCurve.positionAt(const Duration(seconds: 1)), isNull);
      expect(emptyCurve.samplesBetween(0, 1), isEmpty);
      expect(TrajectoryCurve.empty.isEmpty, isTrue);
    });

    test('점 1개는 표본 1개', () {
      final singleCurve = TrajectoryCurve.fromPoints([pointAt(500, 0.4, 0.6)]);
      expect(singleCurve.isEmpty, isFalse);
      expect(singleCurve.samples, [const Offset(0.4, 0.6)]);
      expect(singleCurve.progressAt(const Duration(milliseconds: 499)), 0);
      expect(singleCurve.progressAt(const Duration(milliseconds: 500)), 1);
      expect(singleCurve.positionAt(const Duration(milliseconds: 499)), isNull);
      expect(
        singleCurve.positionAt(const Duration(milliseconds: 900)),
        const Offset(0.4, 0.6),
      );
      expect(singleCurve.samplesBetween(0, 1), [const Offset(0.4, 0.6)]);
    });

    test('점 2개는 직선', () {
      final lineCurve = TrajectoryCurve.fromPoints([
        pointAt(0, 0.2, 0.9),
        pointAt(1000, 0.8, 0.3),
      ]);
      expect(lineCurve.samples.length, samplesPerSpan + 1);
      for (var index = 0; index <= samplesPerSpan; index++) {
        expectOffsetCloseTo(
          lineCurve.samples[index],
          Offset.lerp(
            const Offset(0.2, 0.9),
            const Offset(0.8, 0.3),
            index / samplesPerSpan,
          )!,
        );
      }
    });

    test('같은 위치의 점이 연속돼도 NaN 없음', () {
      final duplicatedCurve = TrajectoryCurve.fromPoints([
        pointAt(0, 0.2, 0.8),
        pointAt(100, 0.2, 0.8),
        pointAt(200, 0.5, 0.3),
        pointAt(300, 0.5, 0.3),
        pointAt(400, 0.5, 0.3),
        pointAt(500, 0.9, 0.6),
      ]);
      expect(
        duplicatedCurve.samples.every((sample) => sample.isFinite),
        isTrue,
      );
      for (var milliseconds = 0; milliseconds <= 500; milliseconds += 10) {
        final time = Duration(milliseconds: milliseconds);
        expect(duplicatedCurve.progressAt(time).isFinite, isTrue);
        expect(duplicatedCurve.positionAt(time)!.isFinite, isTrue);
      }

      final samePlaceCurve = TrajectoryCurve.fromPoints([
        pointAt(0, 0.5, 0.5),
        pointAt(100, 0.5, 0.5),
      ]);
      expect(samePlaceCurve.samples.every((sample) => sample.isFinite), isTrue);
    });

    test('같은 시각의 점이 있어도 진행률이 유한함', () {
      final sameTimeCurve = TrajectoryCurve.fromPoints([
        pointAt(0, 0.1, 0.1),
        pointAt(100, 0.3, 0.3),
        pointAt(100, 0.5, 0.2),
        pointAt(200, 0.8, 0.6),
      ]);
      for (var milliseconds = 0; milliseconds <= 200; milliseconds += 5) {
        final progress = sameTimeCurve.progressAt(
          Duration(milliseconds: milliseconds),
        );
        expect(progress.isFinite, isTrue);
        expect(progress, inInclusiveRange(0, 1));
      }
    });
  });

  group('progressAt', () {
    test('시작 전 0, 끝 이후 1', () {
      expect(curve.startTime, const Duration(milliseconds: 1000));
      expect(curve.endTime, const Duration(milliseconds: 2000));
      expect(curve.progressAt(Duration.zero), 0);
      expect(curve.progressAt(const Duration(milliseconds: 1000)), 0);
      expect(curve.progressAt(const Duration(milliseconds: 2000)), 1);
      expect(curve.progressAt(const Duration(milliseconds: 9000)), 1);
    });

    test('찍은 점 시각마다 진행률이 0에서 1까지 늘어남', () {
      var previousProgress = -1.0;
      for (final point in points) {
        final progress = curve.progressAt(point.time);
        expect(progress, greaterThan(previousProgress));
        previousProgress = progress;
      }
      expect(previousProgress, 1);
    });

    test('중간은 단조 증가', () {
      var previousProgress = -1.0;
      for (var milliseconds = 1000; milliseconds <= 2000; milliseconds += 7) {
        final progress = curve.progressAt(Duration(milliseconds: milliseconds));
        expect(progress, greaterThan(previousProgress));
        previousProgress = progress;
      }
    });
  });

  group('positionAt', () {
    test('시작 전 null, 찍은 점 시각에는 찍은 위치, 끝 이후 마지막 점', () {
      expect(curve.positionAt(const Duration(milliseconds: 999)), isNull);
      for (final point in points) {
        expect(
          (curve.positionAt(point.time)! - point.position).distance,
          lessThan(0.05),
        );
      }
      expect(
        (curve.positionAt(const Duration(seconds: 5))! - points.last.position)
            .distance,
        lessThan(0.05),
      );
    });

    test('표본 사이 시각은 이웃 표본을 보간한 위치와 거의 같음', () {
      const time = Duration(milliseconds: 1300);
      final sampleIndex = curve.progressAt(time) * (curve.samples.length - 1);
      final expected = Offset.lerp(
        curve.samples[sampleIndex.floor()],
        curve.samples[sampleIndex.floor() + 1],
        sampleIndex - sampleIndex.floor(),
      )!;
      expect((curve.positionAt(time)! - expected).distance, lessThan(1e-3));
    });
  });

  group('samplesBetween', () {
    test('전체 구간은 표본 전체', () {
      expect(curve.samplesBetween(0, 1), curve.samples);
    });

    test('양 끝은 보간한 정확한 위치', () {
      final lastSampleIndex = curve.samples.length - 1;
      final startProgress = 10.25 / lastSampleIndex;
      final endProgress = 30.75 / lastSampleIndex;
      final visibleSamples = curve.samplesBetween(startProgress, endProgress);

      expectOffsetCloseTo(
        visibleSamples.first,
        Offset.lerp(curve.samples[10], curve.samples[11], 0.25)!,
      );
      expectOffsetCloseTo(
        visibleSamples.last,
        Offset.lerp(curve.samples[30], curve.samples[31], 0.75)!,
      );
      expect(
        visibleSamples.sublist(1, visibleSamples.length - 1),
        curve.samples.sublist(11, 31),
      );
    });

    test('끝 진행률이 조금 늘면 머리만 조금 이동함', () {
      final lastSampleIndex = curve.samples.length - 1;
      final shorter = curve.samplesBetween(0, 20.2 / lastSampleIndex);
      final longer = curve.samplesBetween(0, 20.3 / lastSampleIndex);
      expect(longer.length, shorter.length);
      final headMoveDistance = (longer.last - shorter.last).distance;
      final sampleGapDistance =
          (curve.samples[21] - curve.samples[20]).distance;
      expect(headMoveDistance, closeTo(sampleGapDistance * 0.1, 1e-9));
    });

    test('같은 진행률은 점 1개, 뒤집힌 구간은 빈 목록, 범위 밖은 잘림', () {
      expect(curve.samplesBetween(0.5, 0.5).length, 1);
      expect(curve.samplesBetween(0.6, 0.4), isEmpty);
      expect(curve.samplesBetween(-1, 2), curve.samples);
    });

    test('표본 위에 정확히 걸친 끝점이 중복되지 않음', () {
      final lastSampleIndex = curve.samples.length - 1;
      final visibleSamples = curve.samplesBetween(
        24 / lastSampleIndex,
        48 / lastSampleIndex,
      );
      expect(visibleSamples.length, 25);
      expectOffsetCloseTo(visibleSamples.first, curve.samples[24]);
      expectOffsetCloseTo(visibleSamples.last, curve.samples[48]);
    });
  });
}
