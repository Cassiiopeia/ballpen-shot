import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/auto_track/application/model_flight_fallback.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import '../../support/table_test_runner.dart';

// 규칙 경로 발사 직후 점 (정규화 위치)
const List<TimedScreenPoint> _ruleLaunchPoints = <TimedScreenPoint>[
  (timeSeconds: 6.30, x: 0.60, y: 0.80),
  (timeSeconds: 6.33, x: 0.61, y: 0.70),
  (timeSeconds: 6.37, x: 0.62, y: 0.60),
];

ImpactCandidate _candidate(
  double timeSeconds, {
  bool isFootRegionVerified = true,
  List<TimedScreenPoint> trackPoints = const <TimedScreenPoint>[],
  bool isModelFlightDiscarded = false,
}) => ImpactCandidate(
  timeSeconds: timeSeconds,
  confidence: 0.9,
  kind: ImpactCandidateKind.ballLaunch,
  trackPoints: trackPoints,
  isFootRegionVerified: isFootRegionVerified,
  isModelFlightDiscarded: isModelFlightDiscarded,
);

/// 모델 후보 > 대체 결과 (규칙 분석 호출 횟수 함께)
Future<({List<ImpactCandidate> filled, int ruleCallCount})> _fill(
  List<ImpactCandidate> modelCandidates,
  List<ImpactCandidate> ruleCandidates,
) async {
  int ruleCallCount = 0;
  final List<ImpactCandidate> filled =
      await ModelFlightFallback.fillEmptyFlights(
        modelCandidates: modelCandidates,
        framesPerSecond: 30,
        analyzeByRules: () async {
          ruleCallCount++;
          return ruleCandidates;
        },
      );
  return (filled: filled, ruleCallCount: ruleCallCount);
}

void main() {
  testRows('모델 비행 점 0개 대체 표 (#177)', <String, FutureOr<void> Function()>{
    '확정인데 점 0개면 ±2프레임 안 규칙 후보 점으로 교체': () async {
      final result = await _fill(
        <ImpactCandidate>[_candidate(6.30)],
        <ImpactCandidate>[_candidate(6.333, trackPoints: _ruleLaunchPoints)],
      );
      expect(result.ruleCallCount, 1);
      expect(result.filled.single.trackPoints, _ruleLaunchPoints);
      expect(result.filled.single.timeSeconds, 6.30);
    },
    '시각이 ±2프레임 밖이면 교체 안 함': () async {
      final result = await _fill(
        <ImpactCandidate>[_candidate(6.30)],
        <ImpactCandidate>[_candidate(6.50, trackPoints: _ruleLaunchPoints)],
      );
      expect(result.filled.single.trackPoints, isEmpty);
    },
    '점이 있거나 발밑 확인이 안 된 후보뿐이면 규칙 분석을 돌리지 않음': () async {
      final result = await _fill(<ImpactCandidate>[
        _candidate(6.30, trackPoints: _ruleLaunchPoints),
        _candidate(9.00, isFootRegionVerified: false),
      ], <ImpactCandidate>[]);
      expect(result.ruleCallCount, 0);
      expect(result.filled[1].trackPoints, isEmpty);
    },
    '모델 연쇄를 버린 타구는 규칙 점 8개 이상일 때만 대체 (#430)': () async {
      final List<TimedScreenPoint> longRulePoints = <TimedScreenPoint>[
        for (int index = 0; index < 8; index++)
          (timeSeconds: 6.30 + index / 30, x: 0.6, y: 0.8 - index * 0.05),
      ];
      for (final List<TimedScreenPoint> rulePoints in <List<TimedScreenPoint>>[
        _ruleLaunchPoints,
        longRulePoints,
      ]) {
        final result = await _fill(
          <ImpactCandidate>[_candidate(6.30, isModelFlightDiscarded: true)],
          <ImpactCandidate>[_candidate(6.30, trackPoints: rulePoints)],
        );
        expect(
          result.filled.single.trackPoints,
          rulePoints == longRulePoints ? longRulePoints : isEmpty,
        );
      }
    },
    '모델 타구 0개면 발밑 영역 판정 타구를 그대로 씀 (먼 구도, #228)': () async {
      final ImpactCandidate footShot = _candidate(6.07);
      final result = await _fill(<ImpactCandidate>[], <ImpactCandidate>[
        footShot,
      ]);
      expect(result.ruleCallCount, 1);
      expect(result.filled, <ImpactCandidate>[footShot]);
    },
  });
}
