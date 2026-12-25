import 'dart:async';

import 'package:ballpen_shot/features/auto_track/application/model_flight_fallback.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_direction_prior.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_sanity_checker.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'synthetic_swing_source.dart';

TimedScreenPoint screenPoint(double seconds, double x, double y) =>
    (timeSeconds: seconds, x: x, y: y);

ImpactCandidate candidateWith(List<TimedScreenPoint> trackPoints) =>
    ImpactCandidate(
      timeSeconds: 1,
      confidence: 0.9,
      kind: ImpactCandidateKind.ballLaunch,
      ballX: 0.78,
      ballY: 0.61,
      trackPoints: trackPoints,
    );

void main() {
  testRows('발사 방향 표: 위로 뜨는 발사만 통과, 몸·클럽·아래 방향은 거부', <
    String,
    FutureOr<void> Function()
  >{
    '모델 타구 0개의 대체 타구는 발사 비행이 있는 것만 씀 (#515)': () async {
      ImpactCandidate ruleShot(ImpactCandidateKind kind) =>
          ImpactCandidate(timeSeconds: 1, confidence: 0.8, kind: kind);
      final List<ImpactCandidate> kept =
          await ModelFlightFallback.fillEmptyFlights(
            modelCandidates: const <ImpactCandidate>[],
            framesPerSecond: 30,
            analyzeByRules: () async => <ImpactCandidate>[
              ruleShot(ImpactCandidateKind.ballMoved),
              ruleShot(ImpactCandidateKind.ballLaunch),
            ],
          );
      expect(
        kept.map((ImpactCandidate shot) => shot.kind),
        <ImpactCandidateKind>[ImpactCandidateKind.ballLaunch],
      );
    },
    '대체 타구는 비행 점이 적거나 방향이 틀리면 버리지 않고 후보로만 (#515)': () async {
      List<TimedScreenPoint> climbing(int count, {double drift = 0}) =>
          <TimedScreenPoint>[
            for (int index = 1; index <= count; index++)
              screenPoint(
                1 + index * 0.03,
                0.78 - index * drift,
                0.61 - index * 0.05,
              ),
          ];
      final List<ImpactCandidate> kept =
          await ModelFlightFallback.fillEmptyFlights(
            modelCandidates: const <ImpactCandidate>[],
            framesPerSecond: 30,
            analyzeByRules: () async => <ImpactCandidate>[
              candidateWith(climbing(8)).verifiedByFootRegion(0.9),
              candidateWith(climbing(7)).verifiedByFootRegion(0.9),
              candidateWith(climbing(8, drift: 0.08)).verifiedByFootRegion(0.9),
            ],
          );
      expect(kept.map(ImpactConfidenceScorer.isConfirmedShot), <bool>[
        true,
        false,
        false,
      ]);
    },
    '티에서 위쪽으로 뜨는 발사는 통과': () {
      final candidate = candidateWith(<TimedScreenPoint>[
        screenPoint(1.03, 0.77, 0.50),
        screenPoint(1.06, 0.76, 0.42),
        screenPoint(1.10, 0.75, 0.36),
      ]);
      expect(LaunchDirectionPrior.isPlausible(candidate), isTrue);
    },
    '티에서 왼쪽 위로 비스듬히 길게 뻗는 몸·클럽 움직임(#53 사례)은 거부': () {
      final candidate = candidateWith(<TimedScreenPoint>[
        screenPoint(1.03, 0.66, 0.55),
        screenPoint(1.06, 0.52, 0.50),
        screenPoint(1.10, 0.35, 0.44),
        screenPoint(1.14, 0.18, 0.37),
      ]);
      expect(LaunchDirectionPrior.isPlausible(candidate), isFalse);
    },
    '아래로 향하는 움직임은 거부': () {
      final candidate = candidateWith(<TimedScreenPoint>[
        screenPoint(1.03, 0.78, 0.70),
        screenPoint(1.06, 0.78, 0.80),
      ]);
      expect(LaunchDirectionPrior.isPlausible(candidate), isFalse);
    },
    '공 위치나 발사 점이 없으면 판단 근거가 없어 통과': () {
      expect(LaunchDirectionPrior.isPlausible(candidateWith(const [])), isTrue);
      const noBall = ImpactCandidate(
        timeSeconds: 1,
        confidence: 0.9,
        kind: ImpactCandidateKind.ballLaunch,
        trackPoints: <TimedScreenPoint>[(timeSeconds: 1, x: 0.1, y: 0.9)],
      );
      expect(LaunchDirectionPrior.isPlausible(noBall), isTrue);
    },
    '확인된 타구 판정에 연결됨: 방향이 틀리면 확정이 아님': () {
      final wrongDirection = candidateWith(<TimedScreenPoint>[
        screenPoint(1.03, 0.60, 0.52),
        screenPoint(1.10, 0.20, 0.38),
      ]);
      expect(ImpactConfidenceScorer.isConfirmedShot(wrongDirection), isFalse);
    },
    '공에서 옆으로 길게 가는 점은 위반, 위로 뜨는 점은 통과': () {
      const List<TimedScreenPoint> sideways = <TimedScreenPoint>[
        (timeSeconds: 1.03, x: 0.52, y: 0.47),
        (timeSeconds: 1.06, x: 0.83, y: 0.43),
      ];
      const List<TimedScreenPoint> upward = <TimedScreenPoint>[
        (timeSeconds: 1.03, x: 0.11, y: 0.45),
        (timeSeconds: 1.06, x: 0.10, y: 0.37),
      ];
      expect(
        LaunchDirectionPrior.findViolationOfPoints(
          ballX: 0.10,
          ballY: 0.53,
          points: sideways,
        ),
        isNotNull,
      );
      expect(
        LaunchDirectionPrior.findViolationOfPoints(
          ballX: 0.10,
          ballY: 0.53,
          points: upward,
        ),
        isNull,
      );
    },
  });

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

  const TrajectorySanityReport demoted = TrajectorySanityReport(
    points: <TimedScreenPoint>[],
    correctedPointCount: 2,
    issueDescriptions: <String>['start far from ball : 9.0 diameters'],
    correctionNotes: <String>[],
    demotionReason: 'start far from ball : 9.0 diameters',
  );

  testRows('확정 점수 표: 사라짐·궤적·타구음 조합, 같은 순간·강등 후보 처리', <
    String,
    FutureOr<void> Function()
  >{
    '짧고 날카로운 타구음은 점수가 높고 둔탁한 소리는 낮음': () async {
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
    },
    '공 사라짐 + 발사 궤적 + 타구음이면 확인된 타구': () {
      expect(score(isAbrupt: true, trackPointCount: 6, clickScore: 1), 1);
      expect(
        score(isAbrupt: true, trackPointCount: 5),
        greaterThanOrEqualTo(ImpactConfidenceScorer.autoAcceptConfidence),
      );
    },
    '궤적 3점 이하나 느린 물체는 발사로 보지 않음': () {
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
    },
    '사라지기만 하고 소리도 궤적도 없으면 후보로도 올리지 않음': () {
      expect(
        score(isAbrupt: true, trackPointCount: 0),
        lessThan(ImpactConfidenceScorer.reviewConfidence),
      );
      expect(
        score(isAbrupt: false, trackPointCount: 0, clickScore: 1),
        lessThan(ImpactConfidenceScorer.reviewConfidence),
      );
    },
    '같은 순간의 후보는 신뢰도 높은 것 하나만 남김': () {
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
    },
    '타구음이 없거나 안 맞아도 영상 점수만으로 확정, 타구음은 가산만': () {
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
    },
    '궤적 없는 후보는 타구음이 받쳐 줄 때만 확정 (소리 없으면 후보로 남음)': () {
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
    },
    '의미 있는 타구음 후보는 소리 내용으로 판단 (빈 목록·약한 소리는 없음)': () {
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
    },
    '강등된 후보는 신뢰도가 높아도 확정이 아님': () {
      const ImpactCandidate sane = ImpactCandidate(
        timeSeconds: 1,
        confidence: 1,
        kind: ImpactCandidateKind.ballLaunch,
        trajectorySanity: TrajectorySanityReport.unchanged(
          <TimedScreenPoint>[],
        ),
      );
      const ImpactCandidate demotedCandidate = ImpactCandidate(
        timeSeconds: 1,
        confidence: 1,
        kind: ImpactCandidateKind.ballLaunch,
        trajectorySanity: demoted,
      );
      expect(ImpactConfidenceScorer.isConfirmedShot(sane), isTrue);
      expect(ImpactConfidenceScorer.isConfirmedShot(demotedCandidate), isFalse);
    },
  });
}
