import 'package:ballpen_shot/features/trajectory/domain/air_path_smoother.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';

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

  testRows('곡선 끝점·진행률 표: 점 수별, 중복, 진행률, 위치, 구간 표본', <String, void Function()>{
    '점 3개 이하는 찍은 점을 정확히 지남': () {
      final threePointCurve = TrajectoryCurve.fromPoints(points.sublist(0, 3));
      for (final point in points.sublist(0, 3)) {
        expectOffsetCloseTo(
          threePointCurve.positionAt(point.time)!,
          point.position,
        );
      }
    },
    '점 0개는 empty': () {
      final emptyCurve = TrajectoryCurve.fromPoints(const <TrajectoryPoint>[]);
      expect(emptyCurve.isEmpty, isTrue);
      expect(emptyCurve.samples, isEmpty);
      expect(emptyCurve.progressAt(const Duration(seconds: 1)), 0);
      expect(emptyCurve.positionAt(const Duration(seconds: 1)), isNull);
      expect(emptyCurve.samplesBetween(0, 1), isEmpty);
      expect(TrajectoryCurve.empty.isEmpty, isTrue);
    },
    '점 1개는 표본 1개': () {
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
    },
    '점 2개는 직선': () {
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
    },
    '같은 위치의 점이 연속돼도 NaN 없음': () {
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
    },
    '같은 시각의 점이 있어도 진행률이 유한함': () {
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
    },
    '타구 뒤 첫 점까지 빈 구간은 처음을 빠르게': () {
      const List<TrajectoryPoint> points = <TrajectoryPoint>[
        TrajectoryPoint(time: Duration.zero, position: Offset(0.7, 0.8)),
        TrajectoryPoint(
          time: Duration(milliseconds: 400),
          position: Offset(0.5, 0.5),
        ),
        TrajectoryPoint(
          time: Duration(milliseconds: 500),
          position: Offset(0.46, 0.45),
        ),
      ];
      final TrajectoryCurve curve = TrajectoryCurve.fromPoints(
        points,
        isOutlierRejectionEnabled: true,
      );
      final double firstPointProgress = curve.progressAt(points[1].time);
      expect(
        curve.progressAt(const Duration(milliseconds: 100)),
        greaterThan(firstPointProgress * 0.45),
      );
    },
    '시작 전 0, 끝 이후 1': () {
      expect(curve.startTime, const Duration(milliseconds: 1000));
      expect(curve.endTime, const Duration(milliseconds: 2000));
      expect(curve.progressAt(Duration.zero), 0);
      expect(curve.progressAt(const Duration(milliseconds: 1000)), 0);
      expect(curve.progressAt(const Duration(milliseconds: 2000)), 1);
      expect(curve.progressAt(const Duration(milliseconds: 9000)), 1);
    },
    '찍은 점 시각마다 진행률이 0에서 1까지 늘어남': () {
      var previousProgress = -1.0;
      for (final point in points) {
        final progress = curve.progressAt(point.time);
        expect(progress, greaterThan(previousProgress));
        previousProgress = progress;
      }
      expect(previousProgress, 1);
    },
    '시작 전 null, 찍은 점 시각에는 찍은 위치, 끝 이후 마지막 점': () {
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
    },
    '양 끝은 보간한 정확한 위치': () {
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
    },
    '같은 진행률은 점 1개, 뒤집힌 구간은 빈 목록, 범위 밖은 잘림': () {
      expect(curve.samplesBetween(0.5, 0.5).length, 1);
      expect(curve.samplesBetween(0.6, 0.4), isEmpty);
      expect(curve.samplesBetween(-1, 2), curve.samples);
    },
    '관측 경로 곡선은 모든 점을 지나고 점 사이는 휘어짐 (땅볼 선 아님)': () {
      // 거의 수직으로 오르다 정점에서 휘어 내려오는 관측 편집 점 (시각 간격 불균등)
      final observedPoints = <TrajectoryPoint>[
        pointAt(0, 0.5, 0.9),
        pointAt(100, 0.505, 0.6),
        pointAt(300, 0.515, 0.35),
        pointAt(600, 0.53, 0.22),
        pointAt(900, 0.56, 0.2),
        pointAt(1100, 0.58, 0.26),
      ];
      final smoothCurve = TrajectoryCurve.fromPoints(
        observedPoints,
        isOutlierRejectionEnabled: true,
        isSmoothFollowing: true,
      );
      expect(smoothCurve.isPathFollowing, isFalse);
      for (final point in observedPoints) {
        expect(
          (smoothCurve.positionAt(point.time)! - point.position).distance,
          lessThan(1e-6),
        );
      }
      // 점 사이는 직선이 아니라 휘어짐 (두 번째 구간 가운데가 현에서 벗어남)
      final chordMiddle = Offset.lerp(
        observedPoints[3].position,
        observedPoints[4].position,
        0.5,
      )!;
      final curveMiddle = smoothCurve.positionAt(
        const Duration(milliseconds: 750),
      )!;
      expect((curveMiddle - chordMiddle).distance, greaterThan(1e-3));
      expect(smoothCurve.samples.every((sample) => sample.isFinite), isTrue);
    },
    '관측 경로의 S자 혹은 곡률 부호 변화 0회로 펴지고 점은 허용 오차 안에서 지남': () {
      // 거의 수직으로 오르는데 가운데 점들이 좌우로 번갈아 벗어난 경로 (선이 오르다 휘었다 돌아오는 혹)
      final humpedPoints = <TrajectoryPoint>[
        pointAt(0, 0.500, 0.90),
        pointAt(100, 0.494, 0.75),
        pointAt(200, 0.504, 0.60),
        pointAt(300, 0.492, 0.45),
        pointAt(400, 0.502, 0.30),
        pointAt(500, 0.510, 0.20),
      ];
      expect(
        AirPathSmoother.countCurvatureSignChanges(<Offset>[
          for (final point in humpedPoints) point.position,
        ]),
        greaterThan(0),
      );
      final smoothCurve = TrajectoryCurve.fromPoints(
        humpedPoints,
        isSmoothFollowing: true,
      );
      expect(AirPathSmoother.countCurvatureSignChanges(smoothCurve.samples), 0);
      for (final point in humpedPoints) {
        expect(
          (smoothCurve.positionAt(point.time)! - point.position).distance,
          lessThanOrEqualTo(AirPathSmoother.maximumPointDeviation),
        );
      }
    },
    '표본 위에 정확히 걸친 끝점이 중복되지 않음': () {
      final lastSampleIndex = curve.samples.length - 1;
      final visibleSamples = curve.samplesBetween(
        24 / lastSampleIndex,
        48 / lastSampleIndex,
      );
      expect(visibleSamples.length, 25);
      expectOffsetCloseTo(visibleSamples.first, curve.samples[24]);
      expectOffsetCloseTo(visibleSamples.last, curve.samples[48]);
    },
  });
}
