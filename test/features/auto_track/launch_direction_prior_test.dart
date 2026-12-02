import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_direction_prior.dart';
import 'package:flutter_test/flutter_test.dart';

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
  group('LaunchDirectionPrior', () {
    test('티에서 위쪽으로 뜨는 발사는 통과', () {
      final candidate = candidateWith(<TimedScreenPoint>[
        screenPoint(1.03, 0.77, 0.50),
        screenPoint(1.06, 0.76, 0.42),
        screenPoint(1.10, 0.75, 0.36),
      ]);
      expect(LaunchDirectionPrior.isPlausible(candidate), isTrue);
    });

    test('티에서 왼쪽 위로 비스듬히 길게 뻗는 몸·클럽 움직임(#53 사례)은 거부', () {
      final candidate = candidateWith(<TimedScreenPoint>[
        screenPoint(1.03, 0.66, 0.55),
        screenPoint(1.06, 0.52, 0.50),
        screenPoint(1.10, 0.35, 0.44),
        screenPoint(1.14, 0.18, 0.37),
      ]);
      expect(LaunchDirectionPrior.isPlausible(candidate), isFalse);
    });

    test('아래로 향하는 움직임은 거부', () {
      final candidate = candidateWith(<TimedScreenPoint>[
        screenPoint(1.03, 0.78, 0.70),
        screenPoint(1.06, 0.78, 0.80),
      ]);
      expect(LaunchDirectionPrior.isPlausible(candidate), isFalse);
    });

    test('공 위치나 발사 점이 없으면 판단 근거가 없어 통과', () {
      expect(LaunchDirectionPrior.isPlausible(candidateWith(const [])), isTrue);
      const noBall = ImpactCandidate(
        timeSeconds: 1,
        confidence: 0.9,
        kind: ImpactCandidateKind.ballLaunch,
        trackPoints: <TimedScreenPoint>[(timeSeconds: 1, x: 0.1, y: 0.9)],
      );
      expect(LaunchDirectionPrior.isPlausible(noBall), isTrue);
    });

    test('확인된 타구 판정에 연결됨: 방향이 틀리면 확정이 아님', () {
      final wrongDirection = candidateWith(<TimedScreenPoint>[
        screenPoint(1.03, 0.60, 0.52),
        screenPoint(1.10, 0.20, 0.38),
      ]);
      expect(ImpactConfidenceScorer.isConfirmedShot(wrongDirection), isFalse);
    });
  });
}
