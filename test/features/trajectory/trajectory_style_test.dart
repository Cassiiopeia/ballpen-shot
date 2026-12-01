import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const red = Color.from(alpha: 1, red: 1, green: 0, blue: 0);
  const blue = Color.from(alpha: 1, red: 0, green: 0, blue: 1);

  group('TrajectoryStyle', () {
    test('copyWith는 지정한 값만 바꿈', () {
      final changed = TrajectoryStyle.fallback.copyWith(
        color: red,
        thickness: 9,
        texture: TrajectoryTexture.chalk,
        tail: TrajectoryTail.short,
        lineEnd: TrajectoryLineEnd.tapered,
        glowLevel: TrajectoryEffectLevel.strong,
        shadowLevel: TrajectoryEffectLevel.soft,
        isFadeOutEnabled: true,
        hasBallMarker: true,
      );
      expect(changed.color, red);
      expect(changed.thickness, 9);
      expect(changed.texture, TrajectoryTexture.chalk);
      expect(changed.tail, TrajectoryTail.short);
      expect(changed.lineEnd, TrajectoryLineEnd.tapered);
      expect(changed.glowLevel, TrajectoryEffectLevel.strong);
      expect(changed.shadowLevel, TrajectoryEffectLevel.soft);
      expect(changed.isFadeOutEnabled, isTrue);
      expect(changed.hasBallMarker, isTrue);
      expect(changed.gradientEndColor, isNull);
      expect(TrajectoryStyle.fallback.copyWith(), TrajectoryStyle.fallback);
    });

    test('gradientEndColor 설정, 유지, null 복원', () {
      final gradientStyle = TrajectoryStyle.fallback.copyWith(
        gradientEndColor: () => blue,
      );
      expect(gradientStyle.gradientEndColor, blue);
      expect(gradientStyle.copyWith(thickness: 3).gradientEndColor, blue);
      expect(
        gradientStyle.copyWith(gradientEndColor: () => null).gradientEndColor,
        isNull,
      );
    });

    test('값이 같으면 같은 객체로 취급', () {
      final first = TrajectoryStyle.fallback.copyWith(color: red);
      final second = TrajectoryStyle.fallback.copyWith(color: red);
      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(first, isNot(first.copyWith(hasBallMarker: true)));
      expect(first, isNot(first.copyWith(gradientEndColor: () => blue)));
    });
  });

  test('TrajectoryPoint는 값으로 비교', () {
    const first = TrajectoryPoint(
      time: Duration(milliseconds: 10),
      position: Offset(0.1, 0.2),
    );
    const second = TrajectoryPoint(
      time: Duration(milliseconds: 10),
      position: Offset(0.1, 0.2),
    );
    expect(first, second);
    expect(first.hashCode, second.hashCode);
  });

  group('trajectoryPresets', () {
    test('8종이고 id와 이름이 겹치지 않음', () {
      expect(trajectoryPresets.length, 8);
      expect(trajectoryPresets.map((preset) => preset.id).toSet().length, 8);
      expect(trajectoryPresets.map((preset) => preset.name).toSet().length, 8);
      expect(trajectoryPresets.map((preset) => preset.name), [
        '볼펜',
        '형광펜',
        '네온',
        '분필',
        '혜성',
        '중계',
        '노을',
        '얇은 선',
      ]);
    });

    test('id는 영문 snake_case, 스타일은 서로 다르고 굵기 범위 안', () {
      final snakeCasePattern = RegExp(r'^[a-z]+(_[a-z]+)*$');
      for (final preset in trajectoryPresets) {
        expect(snakeCasePattern.hasMatch(preset.id), isTrue, reason: preset.id);
        expect(
          preset.style.thickness,
          inInclusiveRange(
            TrajectoryStyle.minimumThickness,
            TrajectoryStyle.maximumThickness,
          ),
        );
      }
      expect(trajectoryPresets.map((preset) => preset.style).toSet().length, 8);
    });
  });
}
