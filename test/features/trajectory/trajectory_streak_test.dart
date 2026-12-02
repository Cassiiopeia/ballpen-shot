import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_streak.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const canvasWidthPixels = 400.0;

  group('TrajectoryCurve.headVelocityAt', () {
    // 1초 동안 오른쪽으로 0.5 이동하는 직선 (속도 0.5/초)
    final straightCurve = TrajectoryCurve.fromPoints(const [
      TrajectoryPoint(
        time: Duration(milliseconds: 1000),
        position: Offset(0.2, 0.5),
      ),
      TrajectoryPoint(
        time: Duration(milliseconds: 2000),
        position: Offset(0.7, 0.5),
      ),
    ]);

    test('일정한 속도로 움직이는 구간은 변위 / 시간', () {
      final velocity = straightCurve.headVelocityAt(
        const Duration(milliseconds: 1500),
      );
      expect(velocity.dx, closeTo(0.5, 1e-9));
      expect(velocity.dy, closeTo(0, 1e-9));
    });

    test('시작 전과 빈 곡선, 점 1개 곡선은 0', () {
      expect(
        straightCurve.headVelocityAt(const Duration(milliseconds: 999)),
        Offset.zero,
      );
      expect(
        TrajectoryCurve.empty.headVelocityAt(const Duration(seconds: 1)),
        Offset.zero,
      );
      final singlePointCurve = TrajectoryCurve.fromPoints(const [
        TrajectoryPoint(time: Duration.zero, position: Offset(0.5, 0.5)),
      ]);
      expect(
        singlePointCurve.headVelocityAt(const Duration(seconds: 1)),
        Offset.zero,
      );
    });

    test('시작 직후는 출발점부터의 변위만 반영해 서서히 커짐', () {
      final earlyVelocity = straightCurve.headVelocityAt(
        const Duration(milliseconds: 1010),
      );
      final laterVelocity = straightCurve.headVelocityAt(
        const Duration(milliseconds: 1040),
      );
      expect(earlyVelocity.dx, greaterThan(0));
      expect(earlyVelocity.dx, lessThan(laterVelocity.dx));
      expect(laterVelocity.dx, lessThan(0.5));
    });

    test('끝난 뒤 표본 구간이 지나면 0', () {
      final justAfterEnd = straightCurve.headVelocityAt(
        const Duration(milliseconds: 2020),
      );
      expect(justAfterEnd.dx, greaterThan(0));
      expect(
        straightCurve.headVelocityAt(
          const Duration(milliseconds: 2000) +
              TrajectoryCurve.velocitySampleWindow,
        ),
        Offset.zero,
      );
    });

    test('빠른 구간의 속도가 느린 구간보다 큼', () {
      final slowingCurve = TrajectoryCurve.fromPoints(const [
        TrajectoryPoint(time: Duration.zero, position: Offset(0.5, 0.9)),
        TrajectoryPoint(
          time: Duration(milliseconds: 200),
          position: Offset(0.5, 0.5),
        ),
        TrajectoryPoint(
          time: Duration(milliseconds: 1200),
          position: Offset(0.5, 0.3),
        ),
      ]);
      final fastSpeed = slowingCurve
          .headVelocityAt(const Duration(milliseconds: 150))
          .distance;
      final slowSpeed = slowingCurve
          .headVelocityAt(const Duration(milliseconds: 900))
          .distance;
      expect(fastSpeed, greaterThan(slowSpeed));
    });

    test('표본 구간이 0 이하면 0', () {
      expect(
        straightCurve.headVelocityAt(
          const Duration(milliseconds: 1500),
          window: Duration.zero,
        ),
        Offset.zero,
      );
    });
  });

  group('TrajectoryStreak.lengthPixels', () {
    double lengthOf(TrajectoryEffectLevel level, double speed) =>
        TrajectoryStreak.lengthPixels(
          level: level,
          speedPixelsPerSecond: speed,
          canvasWidthPixels: canvasWidthPixels,
        );

    test('끔이면 속도와 무관하게 0', () {
      expect(lengthOf(TrajectoryEffectLevel.off, 5000), 0);
    });

    test('정지(속도 0)면 0, 음수 속도도 0', () {
      expect(lengthOf(TrajectoryEffectLevel.strong, 0), 0);
      expect(lengthOf(TrajectoryEffectLevel.strong, -100), 0);
    });

    test('상한 아래에서는 속도에 비례', () {
      for (final level in [
        TrajectoryEffectLevel.soft,
        TrajectoryEffectLevel.strong,
      ]) {
        final length = lengthOf(level, 100);
        expect(length, greaterThan(0));
        expect(lengthOf(level, 200), closeTo(length * 2, 1e-9));
      }
    });

    test('아무리 빨라도 상한을 넘지 않음', () {
      for (final level in [
        TrajectoryEffectLevel.soft,
        TrajectoryEffectLevel.strong,
      ]) {
        final maximumLength = TrajectoryStreak.maximumLengthPixels(
          level,
          canvasWidthPixels,
        );
        expect(maximumLength, lessThan(canvasWidthPixels / 2));
        expect(lengthOf(level, 1e9), maximumLength);
      }
    });

    test('strong이 soft보다 길고 상한도 큼', () {
      expect(
        lengthOf(TrajectoryEffectLevel.strong, 100),
        greaterThan(lengthOf(TrajectoryEffectLevel.soft, 100)),
      );
      expect(
        TrajectoryStreak.maximumLengthPixels(
          TrajectoryEffectLevel.strong,
          canvasWidthPixels,
        ),
        greaterThan(
          TrajectoryStreak.maximumLengthPixels(
            TrajectoryEffectLevel.soft,
            canvasWidthPixels,
          ),
        ),
      );
    });
  });
}
