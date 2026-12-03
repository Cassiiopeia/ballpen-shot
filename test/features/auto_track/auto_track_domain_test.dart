import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_condition_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_track_linker.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_object_evidence.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_object_judge.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_prior_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/slow_motion_judge.dart';
import 'package:flutter_test/flutter_test.dart';

import 'synthetic_swing_source.dart';

void main() {
  group('AnalysisSettings', () {
    test('기준값은 초 단위 정의에 fps를 곱한 프레임 수', () {
      final Map<double, List<int>> expectedByFps = <double, List<int>>{
        // fps: [사라짐 유지, 궤적 탐색 창, 만점 점 수, 궤적 시작 범위, 놓쳐도 되는 프레임]
        30: <int>[8, 8, 4, 5, 2],
        60: <int>[15, 15, 5, 5, 2],
        120: <int>[30, 30, 6, 10, 4],
        240: <int>[60, 40, 6, 20, 8],
      };
      expectedByFps.forEach((double fps, List<int> expected) {
        final AnalysisSettings settings = AnalysisSettings.fromVideo(
          framesPerSecond: fps,
          durationSeconds: 10,
        );
        expect(
          <int>[
            settings.departureHoldFrames,
            settings.trackWindowFrames,
            settings.fullTrackPointCount,
            settings.trackSeedFrames,
            settings.maximumMissedTrackFrames,
          ],
          expected,
          reason: '$fps fps',
        );
        expect(settings.coarseIntervalSeconds, 0.1);
      });
    });

    test('긴 영상은 거친 표본 수 상한에 맞춰 간격을 늘림', () {
      final AnalysisSettings settings = AnalysisSettings.fromVideo(
        framesPerSecond: 30,
        durationSeconds: 60,
      );
      expect(settings.coarseIntervalSeconds, closeTo(0.2, 1e-9));
    });
  });

  group('RestBallFinder', () {
    test('정지한 공을 위치·지름과 함께 찾고, 공이 없으면 찾지 않음', () {
      List<GrayFrame> renderFrames(SyntheticSwingScene scene) {
        final SyntheticSwingSource source = SyntheticSwingSource(scene);
        return <GrayFrame>[
          for (int frameIndex = 0; frameIndex < 60; frameIndex += 6)
            GrayFrame(
              width: SyntheticSwingSource.frameWidth,
              height: SyntheticSwingSource.frameHeight,
              pixels: source.renderFrame(frameIndex),
              timeSeconds: frameIndex / 60,
            ),
        ];
      }

      final AnalysisSettings settings = AnalysisSettings.fromVideo(
        framesPerSecond: 60,
        durationSeconds: 1,
      );
      final List<RestBall> restBalls = RestBallFinder.find(
        renderFrames(const SyntheticSwingScene()),
        settings,
      );
      expect(restBalls, hasLength(1));
      expect(restBalls.single.centerX, closeTo(SyntheticSwingSource.ballX, 1));
      expect(restBalls.single.centerY, closeTo(SyntheticSwingSource.ballY, 1));
      expect(
        restBalls.single.diameter,
        closeTo(2 * SyntheticSwingSource.ballRadius, 1.5),
      );
      expect(
        RestBallFinder.find(
          renderFrames(const SyntheticSwingScene(hasBall: false)),
          settings,
        ),
        isEmpty,
      );
    });
  });

  group('ImpactSoundFinder', () {
    test('짧고 날카로운 타구음은 점수가 높고 둔탁한 소리는 낮음', () async {
      final AudioSamples audio = (await SyntheticSwingSource(
        const SyntheticSwingScene(
          durationSeconds: 4,
          impactTimes: <double>[3.0],
          practiceTimes: <double>[1.5],
        ),
      ).readAudioSamples())!;
      final List<SoundTransient> transients = ImpactSoundFinder.find(audio);
      final SoundTransient click = transients.firstWhere(
        (SoundTransient transient) =>
            (transient.timeSeconds - 3.01).abs() < 0.03,
      );
      expect(click.clickScore, greaterThan(0.8));
      for (final SoundTransient transient in transients) {
        if ((transient.timeSeconds - 1.51).abs() < 0.05) {
          expect(transient.clickScore, lessThan(0.3));
        }
      }
    });
  });

  group('ImpactConfidenceScorer', () {
    final AnalysisSettings settings = AnalysisSettings.fromVideo(
      framesPerSecond: 60,
      durationSeconds: 5,
    );
    double score({
      required bool isAbrupt,
      required int trackPointCount,
      double clickScore = 0,
      bool isFastEnough = true,
    }) => ImpactConfidenceScorer.scoreCandidate(
      isAbrupt: isAbrupt,
      trackScore: ImpactConfidenceScorer.scoreTrack(
        trackPointCount: trackPointCount,
        isAbrupt: isAbrupt,
        isFastEnough: isFastEnough,
        settings: settings,
      ),
      clickScore: clickScore,
    );

    test('공 사라짐 + 발사 궤적 + 타구음이면 확인된 타구', () {
      expect(score(isAbrupt: true, trackPointCount: 6, clickScore: 1), 1);
      expect(
        score(isAbrupt: true, trackPointCount: 5),
        greaterThanOrEqualTo(ImpactConfidenceScorer.autoAcceptConfidence),
      );
    });

    test('궤적 3점 이하나 느린 물체는 발사로 보지 않음', () {
      expect(
        score(isAbrupt: true, trackPointCount: 3, clickScore: 1),
        lessThan(ImpactConfidenceScorer.autoAcceptConfidence),
      );
      expect(
        score(
          isAbrupt: true,
          trackPointCount: 8,
          clickScore: 1,
          isFastEnough: false,
        ),
        lessThan(ImpactConfidenceScorer.autoAcceptConfidence),
      );
    });

    test('사라지기만 하고 소리도 궤적도 없으면 후보로도 올리지 않음', () {
      expect(
        score(isAbrupt: true, trackPointCount: 0),
        lessThan(ImpactConfidenceScorer.reviewConfidence),
      );
      expect(
        score(isAbrupt: false, trackPointCount: 0, clickScore: 1),
        lessThan(ImpactConfidenceScorer.reviewConfidence),
      );
    });

    test('같은 순간의 후보는 신뢰도 높은 것 하나만 남김', () {
      const ImpactCandidate strong = ImpactCandidate(
        timeSeconds: 2.0,
        confidence: 0.9,
        kind: ImpactCandidateKind.ballLaunch,
      );
      const ImpactCandidate weak = ImpactCandidate(
        timeSeconds: 2.05,
        confidence: 0.5,
        kind: ImpactCandidateKind.ballMoved,
      );
      expect(
        ImpactConfidenceScorer.rankCandidates(<ImpactCandidate>[weak, strong]),
        <ImpactCandidate>[strong],
      );
      expect(ImpactConfidenceScorer.isConfirmedShot(strong), isTrue);
      expect(ImpactConfidenceScorer.isConfirmedShot(weak), isFalse);
    });

    test('타구음이 없거나 안 맞아도 영상 점수만으로 확정, 타구음은 가산만', () {
      final double withoutClick = score(isAbrupt: true, trackPointCount: 5);
      final double withClick = score(
        isAbrupt: true,
        trackPointCount: 5,
        clickScore: 1,
      );
      expect(
        withoutClick,
        ImpactConfidenceScorer.departureWeight +
            ImpactConfidenceScorer.trackWeight,
      );
      expect(withClick, 1);
      const ImpactCandidate videoOnly = ImpactCandidate(
        timeSeconds: 2.0,
        confidence: 1.0,
        kind: ImpactCandidateKind.ballLaunch,
        hasMeaningfulSoundCandidate: true,
        clickScore: 0,
      );
      expect(ImpactConfidenceScorer.isConfirmedShot(videoOnly), isTrue);
    });

    test('궤적 없는 후보는 타구음이 받쳐 줄 때만 확정 (소리 없으면 후보로 남음)', () {
      const ImpactCandidate movedWithClick = ImpactCandidate(
        timeSeconds: 2.0,
        confidence: 0.6,
        kind: ImpactCandidateKind.ballMoved,
        clickScore: 0.7,
      );
      const ImpactCandidate movedWithoutClick = ImpactCandidate(
        timeSeconds: 2.0,
        confidence: 0.55,
        kind: ImpactCandidateKind.ballMoved,
        clickScore: 0.1,
      );
      expect(ImpactConfidenceScorer.isConfirmedShot(movedWithClick), isTrue);
      expect(
        ImpactConfidenceScorer.isConfirmedShot(movedWithoutClick),
        isFalse,
      );
    });

    test('의미 있는 타구음 후보는 소리 내용으로 판단 (빈 목록·약한 소리는 없음)', () {
      const SoundTransient weak = (
        timeSeconds: 1.0,
        clickScore: 0.05,
        peakRatio: 50.0,
        highRatio: 0.3,
        decayMilliseconds: 100.0,
      );
      const SoundTransient strong = (
        timeSeconds: 2.0,
        clickScore: 0.9,
        peakRatio: 300.0,
        highRatio: 0.7,
        decayMilliseconds: 40.0,
      );
      expect(
        ImpactConfidenceScorer.hasMeaningfulSoundCandidate(
          const <SoundTransient>[],
        ),
        isFalse,
      );
      expect(
        ImpactConfidenceScorer.hasMeaningfulSoundCandidate(
          const <SoundTransient>[weak],
        ),
        isFalse,
      );
      expect(
        ImpactConfidenceScorer.hasMeaningfulSoundCandidate(
          const <SoundTransient>[weak, strong],
        ),
        isTrue,
      );
    });
  });

  group('RestBallPriorScorer', () {
    RestBall ball({
      double x = 320,
      double y = 300,
      double diameter = 8,
      int first = 0,
      int end = 30,
    }) => RestBall(
      centerX: x,
      centerY: y,
      diameter: diameter,
      firstCoarseIndex: first,
      endCoarseIndex: end,
    );
    double score(RestBall restBall, {double restSeconds = 3}) =>
        RestBallPriorScorer.score(
          restBall: restBall,
          medianDiameter: 8,
          restSeconds: restSeconds,
          frameWidth: 640,
          frameHeight: 360,
        );

    test('화면 아래·가로 중앙·중앙값 크기·오래 정지한 공이 높은 점수', () {
      final double teeBall = score(ball());
      expect(teeBall, greaterThan(score(ball(y: 80))));
      expect(teeBall, greaterThan(score(ball(x: 20))));
      expect(teeBall, greaterThan(score(ball(diameter: 3))));
      expect(teeBall, greaterThan(score(ball(), restSeconds: 0.6)));
    });

    test('지름 중앙값은 정렬 후 가운데 값', () {
      expect(
        RestBallPriorScorer.medianDiameter(<RestBall>[
          ball(diameter: 4),
          ball(diameter: 9),
          ball(diameter: 6),
        ]),
        6,
      );
      expect(RestBallPriorScorer.medianDiameter(const <RestBall>[]), 0);
    });
  });

  group('RestObjectEvidence', () {
    const RestBall restBall = RestBall(
      centerX: 100,
      centerY: 100,
      diameter: 6,
      firstCoarseIndex: 0,
      endCoarseIndex: 10,
    );
    LaunchTrackPoint point(int area) => LaunchTrackPoint(
      frameIndex: 1,
      centerX: 130,
      centerY: 90,
      alongDistance: 30,
      sideDistance: 0,
      area: area,
    );

    test('첫 덩어리가 공 면적 이상이면 공, 훨씬 작으면 공이 아닌 물체', () {
      // 지름 6px 공 면적 약 28px
      expect(
        RestObjectEvidence.isFirstBlobBallSized(<LaunchTrackPoint>[
          point(50),
        ], restBall),
        isTrue,
      );
      expect(
        RestObjectEvidence.isFirstBlobBallSized(<LaunchTrackPoint>[
          point(10),
        ], restBall),
        isFalse,
      );
      expect(
        RestObjectEvidence.isFirstBlobBallSized(
          const <LaunchTrackPoint>[],
          restBall,
        ),
        isFalse,
      );
    });
  });

  group('RestObjectJudge', () {
    test('홀로 놓인 공은 ball, 옷 옆의 밝은 덩어리(신발)는 공이 아님', () async {
      final SyntheticSwingSource source = SyntheticSwingSource(
        const SyntheticSwingScene(),
      );
      final GrayFrame frame = (await source.readGrayFrames(<int>[
        0,
      ], await source.readVideoInfo())).single;
      const RestBall ball = RestBall(
        centerX: SyntheticSwingSource.ballX,
        centerY: SyntheticSwingSource.ballY,
        diameter: 2 * SyntheticSwingSource.ballRadius,
        firstCoarseIndex: 0,
        endCoarseIndex: 1,
      );
      expect(RestObjectJudge.judge(frame, ball).kind, RestObjectKind.ball);
      // 공 위쪽에 어두운 바지, 오른쪽에 이어지는 밝은 신발 몸통
      final Uint8List shoePixels = Uint8List.fromList(frame.pixels);
      for (int row = 232; row < 262; row++) {
        for (int column = 78; column < 116; column++) {
          if (row < 246) shoePixels[row * frame.width + column] = 25;
          if (row >= 247 && row < 254 && column > 98) {
            shoePixels[row * frame.width + column] = 235;
          }
        }
      }
      expect(
        RestObjectJudge.judge(frame.withPixels(shoePixels), ball).kind,
        RestObjectKind.otherObject,
      );
      // 정지 위치가 4~5px 어긋나도 가까운 공을 찾아 판정 (#62)
      expect(
        RestObjectJudge.judge(frame, ball.movedBy(4, -4)).kind,
        RestObjectKind.ball,
      );
      // 옷 위 무늬(둘레 대부분 어두움)는 사라지기만 해도 후보 기준 미만
      const RestObjectJudgement clothingMark = RestObjectJudgement(
        contrast: 120,
        brightRingShare: 0.1,
        sectorSpread: 0.03,
        darkRingShare: 0.89,
        backgroundBrightness: 2,
        backgroundTexture: 1,
      );
      expect(
        ImpactConfidenceScorer.capForRestObject(
          confidence: 0.6,
          isLaunch: false,
          clickScore: 0.52,
          restObject: clothingMark,
        ),
        lessThan(ImpactConfidenceScorer.reviewConfidence),
      );
    });
  });

  group('SlowMotionJudge', () {
    test('실시간 속도는 배율 1, 너무 느리면 배율 추정, 설명할 수 없으면 null', () {
      expect(SlowMotionJudge.judge(55).timeScale, 1);
      expect(SlowMotionJudge.judge(55).isSuspected, isFalse);
      expect(SlowMotionJudge.judge(14).timeScale, 4);
      expect(SlowMotionJudge.judge(14).isSuspected, isTrue);
      expect(SlowMotionJudge.judge(3).timeScale, isNull);
      expect(SlowMotionJudge.judge(900).timeScale, isNull);
    });
  });

  group('LaunchConditionEstimator', () {
    LaunchCondition estimate(
      double speed,
      double elevationDegrees,
      int points,
    ) {
      final double elevation = elevationDegrees * math.pi / 180;
      return LaunchConditionEstimator.estimate(
        observedVelocity: (
          right: 0,
          up: speed * math.sin(elevation),
          forward: speed * math.cos(elevation),
        ),
        trackPointCount: points,
      );
    }

    test('속도와 발사각으로 클럽 구간과 백스핀을 정함', () {
      expect(estimate(70, 11, 8).clubCategory, ClubCategory.driver);
      expect(estimate(70, 11, 8).backspinRpm, 2700);
      expect(estimate(52, 16, 8).clubCategory, ClubCategory.iron);
      expect(estimate(52, 16, 8).backspinRpm, closeTo(6000, 1));
      expect(estimate(42, 26, 8).clubCategory, ClubCategory.wedge);
    });

    test('관측 점이 적으면 발사각을 일반적인 값 쪽으로 당기고 범위 밖은 자름', () {
      expect(estimate(60, 30, 8).elevationDegrees, closeTo(30, 0.01));
      expect(estimate(60, 30, 3).elevationDegrees, closeTo(26, 0.01));
      expect(estimate(60, 1, 8).elevationDegrees, 6);
      expect(estimate(300, 12, 8).speedMetersPerSecond, 85);
    });
  });
}
