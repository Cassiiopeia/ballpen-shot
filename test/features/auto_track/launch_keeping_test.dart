import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/draft_consistency_check.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/scene_cut_detector.dart';
import 'package:ballpen_shot/features/auto_track/domain/slow_motion_judge.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

/// 밝기가 base 부터 40 단계로 퍼진 프레임 (shiftPixels: 같은 장면의 화면 이동)
GrayFrame _frame(int base, {int shiftPixels = 0}) => GrayFrame(
  width: 40,
  height: 40,
  pixels: Uint8List.fromList(<int>[
    for (int index = 0; index < 1600; index++)
      base + (index + shiftPixels) % 40,
  ]),
  timeSeconds: 0,
);

/// 공 위에서 곧게 솟는 점 4개와 초안 2점을 가진 발사 후보
ImpactCandidate _traced({required bool isSlow, double stepY = -0.08}) {
  final List<TimedScreenPoint> points = <TimedScreenPoint>[
    for (int step = 1; step <= 4; step++)
      (timeSeconds: 1 + step / 30, x: 0.5, y: 0.8 + stepY * step),
  ];
  return ImpactCandidate(
    timeSeconds: 1,
    confidence: 0.9,
    kind: ImpactCandidateKind.ballLaunch,
    ballX: 0.5,
    ballY: 0.8,
    trackPoints: points,
    draftPoints: points.sublist(0, 2),
    isSlowMotionSuspected: isSlow,
    clickScore: 1,
  );
}

void main() {
  test('같은 장면의 이동은 컷이 아니고, 밝기 분포가 바뀌면 그 프레임이 컷', () {
    final List<GrayFrame> frames = <GrayFrame>[
      _frame(60),
      _frame(60, shiftPixels: 7),
      _frame(62),
      _frame(180),
    ];
    expect(SceneCutDetector.findFirstCut(frames, fromIndex: 0), 3);
    expect(
      SceneCutDetector.findFirstCut(frames.sublist(0, 3), fromIndex: 0),
      isNull,
    );
  });

  test('속도가 느려 슬로모션이 의심돼도 따라간 점은 남기고 초안만 버림', () {
    final ImpactCandidate result = VanishedBallAnalyzer.confirm(
      _traced(isSlow: true),
      isCutByScene: false,
    );
    expect(result.kind, ImpactCandidateKind.ballLaunch);
    expect(result.trackPoints.length, 4);
    expect(result.draftPoints, isEmpty);
    expect(result.isFootRegionVerified, isTrue);
  });

  test('뒤에 장면 컷이 있으면 초안 없이 따라간 점만', () {
    final ImpactCandidate result = VanishedBallAnalyzer.confirm(
      _traced(isSlow: false),
      isCutByScene: true,
    );
    expect(result.trackPoints.length, 4);
    expect(result.draftPoints, isEmpty);
  });

  test('한 번에 화면 절반 넘게 뛰는 점은 공으로 보지 않음', () {
    final ImpactCandidate result = VanishedBallAnalyzer.confirm(
      _traced(isSlow: true, stepY: -0.5),
      isCutByScene: false,
    );
    expect(result.trackPoints, isEmpty);
  });

  test('발사 속도 검사: 메타데이터 배율이 있으면 그 배율, 없으면 속도로 추정', () {
    expect(SlowMotionJudge.judge(10, metadataTimeScale: 1), (
      timeScale: 1.0,
      isSuspected: false,
    ));
    expect(SlowMotionJudge.judge(10, metadataTimeScale: 4), (
      timeScale: 4.0,
      isSuspected: true,
    ));
    // 배율을 모르는 4배 슬로모션 풀스윙 (관측 15 m/s): 1배로 계산하지 않고 슬로모션 의심
    expect(SlowMotionJudge.judge(15), (timeScale: 4.0, isSuspected: true));
    expect(SlowMotionJudge.judge(45), (timeScale: 1.0, isSuspected: false));
    expect(SlowMotionJudge.judge(3).timeScale, isNull);
    expect(SlowMotionJudge.judge(130).timeScale, isNull);
  });

  test('점이 모자라 발사가 아닌 후보: 속도 범위 안이면 관측 점 선, 파편·흔들림 속도나 속도 없음은 공 위치만', () {
    ImpactCandidate movedWithThreePoints(double? speed) => ImpactCandidate(
      timeSeconds: 1,
      confidence: 0.5,
      kind: ImpactCandidateKind.ballMoved,
      ballX: 0.5,
      ballY: 0.8,
      trackPoints: <TimedScreenPoint>[
        for (int step = 1; step <= 3; step++)
          (timeSeconds: 1 + step / 30, x: 0.5, y: 0.8 - 0.05 * step),
      ],
      launchSpeedMetersPerSecond: speed,
      clickScore: 1,
    );
    final ImpactCandidate chip = VanishedBallAnalyzer.confirm(
      movedWithThreePoints(12),
      isCutByScene: false,
    );
    expect(chip.kind, ImpactCandidateKind.ballLaunch);
    expect(chip.trackPoints.length, 3);
    for (final double? speed in <double?>[3, 150, null]) {
      final ImpactCandidate result = VanishedBallAnalyzer.confirm(
        movedWithThreePoints(speed),
        isCutByScene: false,
      );
      expect(result.kind, ImpactCandidateKind.ballMoved, reason: '$speed');
      expect(result.trackPoints, isEmpty, reason: '$speed');
    }
  });

  test('관측보다 낮게 꺾이는 초안은 관측을 거스름', () {
    final List<TimedScreenPoint> observed = _traced(isSlow: false).trackPoints;
    expect(
      DraftConsistencyCheck.isConsistentWithObserved(observed, observed),
      isTrue,
    );
    expect(
      DraftConsistencyCheck.isConsistentWithObserved(<TimedScreenPoint>[
        for (final TimedScreenPoint point in observed)
          (timeSeconds: point.timeSeconds, x: point.x, y: point.y + 0.1),
      ], observed),
      isFalse,
    );
  });

  test('방향이 아래인 점은 느려도 남기지 않음', () {
    final ImpactCandidate result = VanishedBallAnalyzer.confirm(
      _traced(isSlow: true, stepY: 0.04),
      isCutByScene: false,
    );
    expect(result.kind, ImpactCandidateKind.ballMoved);
    expect(result.trackPoints, isEmpty);
  });
}
