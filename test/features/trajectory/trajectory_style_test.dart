import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_landing_bend.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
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

  testRows(
    '착지 이동 표(#792): 처음 선의 정점·속도 유지, 저장 후에도 되돌리면 처음 선',
    <String, void Function()>{
      for (final (String name, Offset shift) in <(String, Offset)>[
        ('위 3%', const Offset(0, -0.03)),
        ('아래 5%', const Offset(0, 0.05)),
        ('오른쪽 5%', const Offset(0.05, 0)),
      ])
        name: () => _expectStretchedLanding(shift),
    },
  );
}

// 거의 수직으로 올라 오른쪽으로 떨어지는 타구: 상승 2초(관측), 낙하 1.7초(꼬리)
BallFlight _descendingFlight() => BallFlight(
  impactTime: Duration.zero,
  isObservedTrack: true,
  extrapolatedTail: const TrajectoryExtrapolatedTail(
    start: Duration(seconds: 1),
    isLandingReached: true,
  ),
  points: <TrajectoryPoint>[
    for (int step = 0; step <= 37; step++)
      TrajectoryPoint(
        time: Duration(milliseconds: step * 100),
        position: step <= 20
            ? Offset(
                0.605 + 0.015 * step / 20,
                0.85 - 0.48 * (1 - math.pow(1 - step / 20, 2)),
              )
            : Offset(
                0.62 + 0.09 * (step - 20) / 17,
                0.37 + 0.2 * math.pow((step - 20) / 17, 2),
              ),
      ),
  ],
);

// 정점(가장 높은 점)부터 거리 3등분 구간의 평균 속도
({Offset apex, List<double> speeds}) _descentOf(BallFlight flight) {
  final List<TrajectoryPoint> line = <TrajectoryPoint>[
    for (int at = 0; at <= flight.curve.endTime.inMicroseconds; at += 4000)
      TrajectoryPoint(
        time: Duration(microseconds: at),
        position: flight.curve.positionAt(Duration(microseconds: at))!,
      ),
  ];
  int apex = 0;
  for (int index = 1; index < line.length; index++) {
    if (line[index].position.dy < line[apex].position.dy) apex = index;
  }
  final List<double> lengths = <double>[0];
  for (int index = apex + 1; index < line.length; index++) {
    final Offset delta = line[index].position - line[index - 1].position;
    lengths.add(lengths.last + Offset(delta.dx * 9 / 16, delta.dy).distance);
  }
  double secondsAt(double length) =>
      lengths.indexWhere((double reached) => reached >= length) * 0.004;
  return (
    apex: line[apex].position,
    speeds: <double>[
      for (int third = 0; third < 3; third++)
        lengths.last /
            3 /
            (secondsAt(lengths.last * (third + 1) / 3.001) -
                secondsAt(lengths.last * third / 3)),
    ],
  );
}

void _expectStretchedLanding(Offset shift) {
  final BallFlight first = _descendingFlight();
  final Offset landing = first.points.last.position;
  final BallFlight moved = TrajectoryLandingBend.moveLanding(
    first,
    landing + shift,
    videoAspectRatio: 9 / 16,
  );
  final ({Offset apex, List<double> speeds}) before = _descentOf(first);
  final ({Offset apex, List<double> speeds}) after = _descentOf(moved);
  expect((after.apex - before.apex).distance, lessThan(0.002));
  for (int third = 0; third < 3; third++) {
    expect(after.speeds[third] / before.speeds[third], closeTo(1, 0.05));
  }
  expect(moved.points.last.position, landing + shift);
  // 저장 후 다시 열어 처음 착지로 되돌리면 처음 타구
  final BallFlight reopened = BallFlight.fromJson(
    jsonDecode(jsonEncode(moved.toJson())),
  )!;
  expect(reopened.curve.samples, moved.curve.samples);
  final BallFlight restored = TrajectoryLandingBend.moveLanding(
    reopened,
    landing,
    videoAspectRatio: 9 / 16,
  );
  expect(restored, first);
}
