import 'dart:ui';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

void main() {
  const Color red = Color.from(alpha: 1, red: 1, green: 0, blue: 0);

  testRows('스타일 하위 호환·프리셋 id 표: 옛 저장본 읽기, 저장된 샷이 참조하는 id 유지', <
    String,
    void Function()
  >{
    '잔상 항목이 없는 예전 JSON은 끔으로 읽고 나머지는 그대로': () {
      final style = TrajectoryStyle.fallback.copyWith(
        color: red,
        thickness: 8,
        glowLevel: TrajectoryEffectLevel.strong,
        streakLevel: TrajectoryEffectLevel.strong,
      );
      final legacyJson = style.toJson()..remove('streakLevel');
      expect(
        TrajectoryStyle.fromJson(legacyJson),
        style.copyWith(streakLevel: TrajectoryEffectLevel.off),
      );
      expect(
        TrajectoryStyle.fromJson(<String, Object?>{
          ...legacyJson,
          'streakLevel': 3,
        }).streakLevel,
        TrajectoryEffectLevel.off,
      );
    },
    '원근 옵션 폐지(#246): 옛 저장본의 depthLevel(끔 포함)은 무시하고 나머지 값 유지, 새 저장본에 쓰지 않음': () {
      final style = TrajectoryStyle.fallback.copyWith(color: red, thickness: 8);
      for (final String legacyDepthLevel in <String>['off', 'soft', 'strong']) {
        expect(
          TrajectoryStyle.fromJson(<String, Object?>{
            ...style.toJson(),
            'depthLevel': legacyDepthLevel,
          }),
          style,
        );
      }
      expect(style.toJson().containsKey('depthLevel'), isFalse);
    },
    '2색 항목(peakColor)이 없는 옛 저장본은 2색 꺼짐, 저장 > 복원은 값 유지': () {
      final Map<String, Object?> oldJson =
          trajectoryPresets.first.style.toJson()..remove('peakColor');
      expect(TrajectoryStyle.fromJson(oldJson).peakColor, isNull);
      final TrajectoryStyle duoStyle = trajectoryPresets[1].style;
      expect(duoStyle.peakColor, isNotNull);
      expect(TrajectoryStyle.fromJson(duoStyle.toJson()), duoStyle);
    },
    '머리·착지·정점·흐름·선 모양(#251)이 없는 옛 저장본: 모두 끔, 옛 공 표식 켬은 공 머리, 저장 > 복원 유지': () {
      final Map<String, Object?> legacyJson =
          trajectoryPresets.first.style.toJson()
            ..remove('headEffect')
            ..remove('landingEffect')
            ..remove('hasApexMarker')
            ..remove('isFlowEnabled')
            ..remove('linePattern');
      final TrajectoryStyle legacyStyle = TrajectoryStyle.fromJson(legacyJson);
      expect(legacyStyle, trajectoryPresets.first.style);
      expect(
        TrajectoryStyle.fromJson(<String, Object?>{
          ...legacyJson,
          'hasBallMarker': true,
        }).headEffect,
        TrajectoryHeadEffect.ball,
      );
      final TrajectoryStyle accentStyle = trajectoryPresets
          .firstWhere((TrajectoryPreset preset) => preset.id == 'dot')
          .style
          .copyWith(isFlowEnabled: true);
      expect(TrajectoryStyle.fromJson(accentStyle.toJson()), accentStyle);
      // 옛 앱이 읽어도 머리가 보이도록 공 표식 켬을 함께 기록
      expect(accentStyle.toJson()['hasBallMarker'], isTrue);
    },
    '비교표에서 무료와 PRO 가 다른 줄은 무료에서 잠기고 PRO 에서 열림 (#788)': () {
      for (final ProComparisonRow row in FeatureAccess.comparisonRows) {
        if (row.free == row.pro) {
          expect(row.isOpenTo, isNull, reason: row.feature.name);
          continue;
        }
        expect(
          row.isOpenTo!(const FeatureAccess(AppTier.free)),
          isFalse,
          reason: row.feature.name,
        );
        expect(
          row.isOpenTo!(const FeatureAccess(AppTier.pro)),
          isTrue,
          reason: row.feature.name,
        );
      }
    },
    '앞 3개 프리셋 id 순서 유지': () {
      expect(
        trajectoryPresets.take(3).map((TrajectoryPreset preset) => preset.id),
        <String>['tour', 'broadcast_duo', 'clean'],
      );
    },
    '저장된 샷이 참조하는 기존 id 8개는 순서와 값 유지 (투어·중계 2색·클린 뒤)': () {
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
    },
    '프리셋 id는 겹치지 않는 영문 snake_case, 굵기는 범위 안': () {
      final RegExp snakeCasePattern = RegExp(r'^[a-z]+(_[a-z]+)*$');
      for (final TrajectoryPreset preset in trajectoryPresets) {
        expect(snakeCasePattern.hasMatch(preset.id), isTrue, reason: preset.id);
        expect(
          preset.style.thickness,
          inInclusiveRange(
            TrajectoryStyle.minimumThickness,
            TrajectoryStyle.maximumThickness,
          ),
          reason: preset.id,
        );
      }
      expect(
        trajectoryPresets.map((TrajectoryPreset preset) => preset.id).toSet(),
        hasLength(trajectoryPresets.length),
      );
    },
  });

  test('착지 표시 대상: 착지까지 계산된 꼬리, 직접 찍은 타구, 땅볼만 (#668)', () {
    const Duration impact = Duration(seconds: 1);
    TrajectoryExtrapolatedTail tail({required bool isLandingReached}) =>
        TrajectoryExtrapolatedTail(
          start: impact,
          isLandingReached: isLandingReached,
        );
    expect(BallFlight().isLandingEnd, isTrue);
    expect(BallFlight(impactTime: impact).isLandingEnd, isFalse);
    expect(
      BallFlight(impactTime: impact, isPathFollowing: true).isLandingEnd,
      isTrue,
    );
    for (final bool isReached in <bool>[true, false]) {
      expect(
        BallFlight(
          impactTime: impact,
          extrapolatedTail: tail(isLandingReached: isReached),
        ).isLandingEnd,
        isReached,
      );
    }
  });
}
