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
        depthLevel: TrajectoryEffectLevel.strong,
        streakLevel: TrajectoryEffectLevel.soft,
        isFadeOutEnabled: true,
        hasBallMarker: true,
        isGroundFadeEnabled: false,
        hasEdge: true,
      );
      expect(changed.isGroundFadeEnabled, isFalse);
      expect(changed.hasEdge, isTrue);
      expect(changed.depthLevel, TrajectoryEffectLevel.strong);
      expect(changed.streakLevel, TrajectoryEffectLevel.soft);
      expect(changed.copyWith(thickness: 3).depthLevel, changed.depthLevel);
      expect(changed.copyWith(thickness: 3).streakLevel, changed.streakLevel);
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
      expect(
        first,
        isNot(first.copyWith(depthLevel: TrajectoryEffectLevel.soft)),
      );
      expect(
        first,
        isNot(first.copyWith(streakLevel: TrajectoryEffectLevel.soft)),
      );
    });

    test('원근·잔상 기본값은 끔, JSON 왕복하면 같은 스타일', () {
      expect(TrajectoryStyle.fallback.depthLevel, TrajectoryEffectLevel.off);
      expect(TrajectoryStyle.fallback.streakLevel, TrajectoryEffectLevel.off);
      final style = TrajectoryStyle.fallback.copyWith(
        depthLevel: TrajectoryEffectLevel.strong,
        streakLevel: TrajectoryEffectLevel.soft,
      );
      final json = style.toJson();
      expect(json['depthLevel'], 'strong');
      expect(json['streakLevel'], 'soft');
      expect(TrajectoryStyle.fromJson(json), style);
    });

    test('원근·잔상 항목이 없는 예전 JSON은 끔으로 읽고 나머지는 그대로', () {
      final style = TrajectoryStyle.fallback.copyWith(
        color: red,
        thickness: 8,
        glowLevel: TrajectoryEffectLevel.strong,
        depthLevel: TrajectoryEffectLevel.strong,
        streakLevel: TrajectoryEffectLevel.strong,
      );
      final legacyJson = style.toJson()
        ..remove('depthLevel')
        ..remove('streakLevel');
      expect(
        TrajectoryStyle.fromJson(legacyJson),
        style.copyWith(
          depthLevel: TrajectoryEffectLevel.off,
          streakLevel: TrajectoryEffectLevel.off,
        ),
      );
      expect(
        TrajectoryStyle.fromJson(<String, Object?>{
          ...legacyJson,
          'depthLevel': 'unknown',
          'streakLevel': 3,
        }).depthLevel,
        TrajectoryEffectLevel.off,
      );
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
    test('14종이고 id와 이름이 겹치지 않음', () {
      expect(trajectoryPresets.length, 14);
      expect(trajectoryPresets.map((preset) => preset.id).toSet().length, 14);
      expect(trajectoryPresets.map((preset) => preset.name).toSet().length, 14);
      expect(trajectoryPresets.map((preset) => preset.name), [
        '투어',
        '중계 2색',
        '클린',
        '볼펜',
        '형광펜',
        '네온',
        '분필',
        '혜성',
        '중계',
        '노을',
        '얇은 선',
        '트레이서',
        '유성',
        '레이저',
      ]);
    });

    test('투어·클린: 불투명 단색, 강한 원근, 가장자리 없음, 지면 페이드, 효과 없음', () {
      expect(trajectoryPresets.first.id, 'tour');
      expect(trajectoryPresets[2].id, 'clean');
      for (final preset in [trajectoryPresets[0], trajectoryPresets[2]]) {
        final style = preset.style;
        expect(style.depthLevel, TrajectoryEffectLevel.strong);
        expect(style.hasEdge, isFalse);
        expect(style.isGroundFadeEnabled, isTrue);
        expect(style.glowLevel, TrajectoryEffectLevel.off);
        expect(style.streakLevel, TrajectoryEffectLevel.off);
        expect(style.shadowLevel, TrajectoryEffectLevel.off);
        expect(style.gradientEndColor, isNull);
        expect(style.tail, TrajectoryTail.full);
        expect(style.lineEnd, TrajectoryLineEnd.round);
        expect(style.isFadeOutEnabled, isFalse);
      }
      expect(trajectoryPresets[0].style.thickness, 9);
      expect(trajectoryPresets[2].style.thickness, 4);
    });

    test('저장된 샷이 참조하는 기존 id 8개는 순서와 값 유지 (투어·중계 2색·클린 뒤)', () {
      expect(trajectoryPresets.skip(3).take(8).map((preset) => preset.id), [
        'ballpen',
        'highlighter',
        'neon',
        'chalk',
        'comet',
        'broadcast',
        'sunset',
        'thin_line',
      ]);
    });

    test('펜 질감 프리셋은 원근 약하게·잔상 끔, 새 프리셋은 원근·잔상 켬', () {
      TrajectoryStyle styleOf(String presetId) =>
          trajectoryPresets.firstWhere((preset) => preset.id == presetId).style;
      for (final presetId in ['ballpen', 'highlighter', 'chalk', 'thin_line']) {
        expect(styleOf(presetId).depthLevel, TrajectoryEffectLevel.soft);
        expect(styleOf(presetId).streakLevel, TrajectoryEffectLevel.off);
      }
      for (final presetId in ['tracer', 'meteor', 'laser']) {
        expect(styleOf(presetId).depthLevel, isNot(TrajectoryEffectLevel.off));
        expect(styleOf(presetId).streakLevel, isNot(TrajectoryEffectLevel.off));
      }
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
      expect(
        trajectoryPresets.map((preset) => preset.style).toSet().length,
        14,
      );
    });
  });
}
