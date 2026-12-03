import 'dart:math' as math;

import 'ball_departure_finder.dart';
import 'dense_analyzer.dart';
import 'impact_candidate.dart';
import 'impact_confidence_scorer.dart';
import 'launch_direction_prior.dart';
import 'observed_track_check.dart';
import 'rest_ball.dart';
import 'scene_cut_detector.dart';
import 'slow_motion_judge.dart';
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

/// 확인한 공에서 출발하는 발사 추적·물리 흐름 > 타구 확정
/// 남기는 선 3종: 물리 초안 / 관측 점만(초안을 못 믿음: 슬로모션·건전성 강등·장면 컷) / 없음(공 위치만)
abstract final class VanishedBallAnalyzer {
  static ImpactCandidate analyze(VanishedBallAnalysisInput input) {
    final int departureIndex =
        input.ball.departureFrame - input.dense.range.firstFrameIndex;
    // 타격 뒤 장면 컷 앞까지만 분석 (컷 너머의 다른 장면을 공으로 잇지 않게)
    final int? cutIndex = SceneCutDetector.findFirstCut(
      input.dense.denseFrames,
      fromIndex: departureIndex,
    );
    final DenseAnalysisInput dense = cutIndex == null
        ? input.dense
        : input.dense.endingBefore(cutIndex);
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
    return confirm(
      DenseAnalyzer.buildCandidate(
        dense,
        frameSet,
        restBall,
        DenseDeparture(
          impactIndex: departureIndex.clamp(1, frameSet.judged.length - 1),
          isAbrupt: true,
        ),
        isVerifiedBall: true,
      ),
      isCutByScene: cutIndex != null,
    );
  }

  /// 발사 속도 근거: 발사 판정 통과, 또는 점이 모자라 발사가 아니어도 관측 속도가 파편·흔들림보다 빠르고 상한 이하
  static bool _hasLaunchSpeed(ImpactCandidate traced) {
    final double? speed = traced.launchSpeedMetersPerSecond;
    return traced.kind == ImpactCandidateKind.ballLaunch ||
        (speed != null && SlowMotionJudge.isLaunchSpeedInRange(speed));
  }

  /// 사라짐이 확인된 타구: 건전성·방향을 통과한 초안 > 방향을 믿을 수 있는 관측 점 > 공 위치만
  static ImpactCandidate confirm(
    ImpactCandidate traced, {
    required bool isCutByScene,
  }) {
    final bool isDirectionPlausible = LaunchDirectionPrior.isPlausible(traced);
    final bool isDraftUsable =
        traced.kind == ImpactCandidateKind.ballLaunch &&
        isDirectionPlausible &&
        !isCutByScene &&
        traced.draftPoints.isNotEmpty &&
        !traced.isSlowMotionSuspected &&
        !(traced.trajectorySanity?.isDemoted ?? false);
    final double confidence = math.min(
      1,
      ImpactConfidenceScorer.autoAcceptConfidence +
          ImpactConfidenceScorer.soundBonusWeight * traced.clickScore,
    );
    if (isDraftUsable) {
      return traced.verifiedByFootRegion(
        math.max(confidence, traced.confidence),
      );
    }
    return _keepObservedOnly(traced, confidence);
  }

  /// 비행 점 근거가 없는 초안 버림 (초안이 없으면 그대로): 관측 점 선 조건을 지키면 관측 점만, 아니면 공 위치만
  static ImpactCandidate withoutDraft(ImpactCandidate candidate) =>
      candidate.draftPoints.isEmpty
      ? candidate
      : _keepObservedOnly(candidate, candidate.confidence);

  /// 초안 없이 남길 후보: 화면에서 따라간 점이 믿을 만하면 관측 점 발사, 아니면 공 위치만
  static ImpactCandidate _keepObservedOnly(
    ImpactCandidate traced,
    double confidence,
  ) {
    // 초안을 못 믿어도 화면에서 따라간 점은 그대로 맞음 (공 크기·방향 기각 사유가 없고 발사 속도 범위 안일 때)
    final bool isObservedTrackKept =
        LaunchDirectionPrior.isPlausible(traced) &&
        traced.launchRejectionReason == null &&
        _hasLaunchSpeed(traced) &&
        ObservedTrackCheck.isDrawable(traced);
    return ImpactCandidate(
      timeSeconds: traced.timeSeconds,
      confidence: confidence,
      kind: isObservedTrackKept
          ? ImpactCandidateKind.ballLaunch
          : ImpactCandidateKind.ballMoved,
      ballX: traced.ballX,
      ballY: traced.ballY,
      trackPoints: isObservedTrackKept
          ? traced.trackPoints
          : const <TimedScreenPoint>[],
      isSlowMotionSuspected:
          isObservedTrackKept && traced.isSlowMotionSuspected,
      hasMeaningfulSoundCandidate: traced.hasMeaningfulSoundCandidate,
      clickScore: traced.clickScore,
      launchRejectionReason: traced.launchRejectionReason,
      isFootRegionVerified: true,
    );
  }
}
