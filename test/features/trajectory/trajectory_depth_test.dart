import 'package:ballpen_shot/features/trajectory/domain/trajectory_depth.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const progressStepCount = 100;
  const activeLevels = [
    TrajectoryEffectLevel.soft,
    TrajectoryEffectLevel.strong,
  ];

  test('끔이면 굵기 배율과 불투명도가 항상 1', () {
    for (var step = 0; step <= progressStepCount; step++) {
      final progress = step / progressStepCount;
      expect(
        TrajectoryDepth.widthFactorAt(TrajectoryEffectLevel.off, progress),
        1,
      );
      expect(TrajectoryDepth.opacityAt(TrajectoryEffectLevel.off, progress), 1);
    }
  });

  test('출발점은 1, 진행할수록 굵기 배율과 불투명도가 단조 감소', () {
    for (final level in activeLevels) {
      expect(TrajectoryDepth.widthFactorAt(level, 0), 1);
      expect(TrajectoryDepth.opacityAt(level, 0), 1);
      for (var step = 1; step <= progressStepCount; step++) {
        final previousProgress = (step - 1) / progressStepCount;
        final progress = step / progressStepCount;
        expect(
          TrajectoryDepth.widthFactorAt(level, progress),
          lessThan(TrajectoryDepth.widthFactorAt(level, previousProgress)),
        );
        expect(
          TrajectoryDepth.opacityAt(level, progress),
          lessThan(TrajectoryDepth.opacityAt(level, previousProgress)),
        );
      }
    }
  });

  test('처음에 빨리 줄고 뒤로 갈수록 완만 (앞 절반 감소량 > 뒤 절반 감소량)', () {
    for (final level in activeLevels) {
      final frontDrop =
          TrajectoryDepth.widthFactorAt(level, 0) -
          TrajectoryDepth.widthFactorAt(level, 0.5);
      final backDrop =
          TrajectoryDepth.widthFactorAt(level, 0.5) -
          TrajectoryDepth.widthFactorAt(level, 1);
      expect(frontDrop, greaterThan(backDrop));
    }
  });

  test('strong이 soft보다 더 가늘고 옅음, 끝에서도 하한 이상', () {
    expect(
      TrajectoryDepth.widthFactorAt(TrajectoryEffectLevel.strong, 1),
      lessThan(TrajectoryDepth.widthFactorAt(TrajectoryEffectLevel.soft, 1)),
    );
    expect(
      TrajectoryDepth.opacityAt(TrajectoryEffectLevel.strong, 1),
      lessThan(TrajectoryDepth.opacityAt(TrajectoryEffectLevel.soft, 1)),
    );
    for (final level in activeLevels) {
      expect(
        TrajectoryDepth.widthFactorAt(level, 1),
        greaterThanOrEqualTo(TrajectoryDepth.minimumWidthFactor),
      );
      expect(
        TrajectoryDepth.opacityAt(level, 1),
        greaterThanOrEqualTo(TrajectoryDepth.minimumOpacity),
      );
    }
    expect(TrajectoryDepth.minimumWidthFactor, greaterThan(0));
    expect(TrajectoryDepth.minimumOpacity, greaterThan(0));
  });

  test('범위 밖 진행률은 0..1로 잘라 계산', () {
    for (final level in activeLevels) {
      expect(TrajectoryDepth.widthFactorAt(level, -1), 1);
      expect(
        TrajectoryDepth.widthFactorAt(level, 5),
        TrajectoryDepth.widthFactorAt(level, 1),
      );
      expect(
        TrajectoryDepth.opacityAt(level, 5),
        TrajectoryDepth.opacityAt(level, 1),
      );
    }
  });
}
