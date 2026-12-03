import 'dart:math' as math;

import 'ball_departure_finder.dart';
import 'dense_analyzer.dart';
import 'impact_candidate.dart';
import 'impact_confidence_scorer.dart';
import 'launch_direction_prior.dart';
import 'rest_ball.dart';
import 'vanished_ball.dart';

/// 사라진 공의 구간 분석 입력: 구간 전 프레임 분석 입력, 원본 해상도에서 확인한 공, 원본 폭
class VanishedBallAnalysisInput {
  const VanishedBallAnalysisInput({
    required this.dense,
    required this.ball,
    required this.sourceWidth,
  });

  // referencePixels는 공 좌표의 기준 프레임 화소
  final DenseAnalysisInput dense;
  final VanishedBall ball;
  final int sourceWidth;
}

/// 확인한 공에서 출발하는 발사 추적·물리 흐름 > 타구 확정 (발사가 믿을 만하지 않으면 공 위치만)
abstract final class VanishedBallAnalyzer {
  static ImpactCandidate analyze(VanishedBallAnalysisInput input) {
    final DenseAnalysisInput dense = input.dense;
    final DenseFrameSet frameSet = DenseAnalyzer.prepareFrames(dense);
    final double scale = frameSet.judged.first.frame.width / input.sourceWidth;
    // 원본 px > 분석 px (화소 중심 기준)
    final RestBall restBall = RestBall(
      centerX: (input.ball.x + 0.5) * scale - 0.5,
      centerY: (input.ball.y + 0.5) * scale - 0.5,
      diameter: input.ball.diameter * scale,
      firstCoarseIndex: 0,
      endCoarseIndex: 0,
    );
    final int impactIndex =
        (input.ball.departureFrame - dense.range.firstFrameIndex).clamp(
          1,
          frameSet.judged.length - 1,
        );
    return _confirm(
      DenseAnalyzer.buildCandidate(
        dense,
        frameSet,
        restBall,
        DenseDeparture(impactIndex: impactIndex, isAbrupt: true),
        isVerifiedBall: true,
      ),
    );
  }

  /// 사라짐이 확인된 타구: 발사 궤적은 건전성·방향·속도를 통과할 때만 남김
  static ImpactCandidate _confirm(ImpactCandidate traced) {
    final bool isLaunchUsable =
        traced.kind == ImpactCandidateKind.ballLaunch &&
        !traced.isSlowMotionSuspected &&
        !(traced.trajectorySanity?.isDemoted ?? false) &&
        LaunchDirectionPrior.isPlausible(traced);
    final double confidence = math.min(
      1,
      ImpactConfidenceScorer.autoAcceptConfidence +
          ImpactConfidenceScorer.soundBonusWeight * traced.clickScore,
    );
    if (isLaunchUsable) {
      return traced.verifiedByFootRegion(
        math.max(confidence, traced.confidence),
      );
    }
    return ImpactCandidate(
      timeSeconds: traced.timeSeconds,
      confidence: confidence,
      kind: ImpactCandidateKind.ballMoved,
      ballX: traced.ballX,
      ballY: traced.ballY,
      hasMeaningfulSoundCandidate: traced.hasMeaningfulSoundCandidate,
      clickScore: traced.clickScore,
      launchRejectionReason: traced.launchRejectionReason,
      isFootRegionVerified: true,
    );
  }
}
