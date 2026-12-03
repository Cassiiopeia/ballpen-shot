import 'analysis_settings.dart';
import 'impact_confidence_scorer.dart';
import 'launch_condition_estimator.dart';
import 'launch_direction_prior.dart';
import 'launch_motion_fitter.dart';
import 'launch_track_linker.dart';
import 'rest_ball.dart';
import 'rest_object_evidence.dart';
import 'screen_trajectory_builder.dart';
import 'slow_motion_judge.dart';

/// 속도 검사 결과: 슬로모션 판정, 궤적 점수, 발사 여부, 발사면 추정 조건
class LaunchJudgement {
  const LaunchJudgement({
    required this.judgement,
    required this.trackScore,
    required this.isLaunch,
    required this.condition,
    required this.rejectionReason,
  });

  final SlowMotionJudgement judgement;
  final double trackScore;
  final bool isLaunch;
  final LaunchCondition? condition;
  final String? rejectionReason;
}

/// 발사 판정: 방향·속도·첫 덩어리 크기 검사 > 궤적 점수 > 발사면 조건 추정, 기각 사유
abstract final class LaunchJudge {
  /// 속도 검사: 실시간 샷 속도이거나 슬로모션 배율로 설명되는 속도여야 발사로 인정 > 발사면 조건 추정
  /// 첫 덩어리가 공 크기가 아니거나 발사 방향 조건을 어기면 몸·클럽 움직임으로 보고 궤적 근거를 버림
  static LaunchJudgement judge(
    LaunchMotion? motion,
    List<LaunchTrackPoint> track,
    RestBall restBall,
    bool isAbrupt,
    AnalysisSettings settings,
    ScreenObservedPoints screenPoints, {
    bool isVerifiedBall = false,
  }) {
    final String? directionViolation =
        LaunchDirectionPrior.findViolationOfPoints(
          ballX: screenPoints.ballPoint.x,
          ballY: screenPoints.ballPoint.y,
          points: screenPoints.trackPoints,
        );
    final int trackPointCount = track.length;
    final SlowMotionJudgement judgement = motion == null
        ? (timeScale: null, isSuspected: false)
        : SlowMotionJudge.judge(motion.speedMetersPerSecond);
    final double? timeScale = judgement.timeScale;
    // 첫 덩어리가 공 크기가 아니면 정지 물체가 공이 아님 (신발·장갑·구름 가장자리)
    // 원본 해상도에서 확인한 공은 하한 완화: 첫 프레임에 이미 멀어져 정지 공보다 작게 찍힘
    final bool isBallSized =
        (isVerifiedBall &&
            RestObjectEvidence.isCredibleVerifiedLaunch(track, restBall)) ||
        RestObjectEvidence.isFirstBlobBallSized(track, restBall);
    final double trackScore = ImpactConfidenceScorer.scoreTrack(
      trackPointCount: trackPointCount,
      isAbrupt: isAbrupt,
      isFastEnough:
          timeScale != null && isBallSized && directionViolation == null,
      settings: settings,
    );
    final bool isLaunch = trackScore > 0;
    final LaunchCondition? condition = isLaunch && motion != null
        ? LaunchConditionEstimator.estimate(
            observedVelocity: motion.velocity,
            trackPointCount: trackPointCount,
            timeScale: timeScale!,
          )
        : null;
    return LaunchJudgement(
      judgement: judgement,
      trackScore: trackScore,
      isLaunch: isLaunch,
      condition: condition,
      rejectionReason: _describeLaunchRejection(
        track,
        restBall,
        isBallSized,
        directionViolation,
      ),
    );
  }

  /// 궤적이 최소 점 수 이상인데 발사로 보지 않은 사유 (첫 덩어리 크기, 발사 방향), 없으면 null
  static String? _describeLaunchRejection(
    List<LaunchTrackPoint> track,
    RestBall restBall,
    bool isBallSized,
    String? directionViolation,
  ) {
    if (track.length < AnalysisSettings.minimumTrackPointCount) return null;
    if (!isBallSized) {
      return 'first blob ${RestObjectEvidence.measureFirstBlobAreaRatio(track, restBall).toStringAsFixed(2)}x of rest object area'
          ' (min ${RestObjectEvidence.minimumFirstBlobAreaRatio})';
    }
    return directionViolation == null
        ? null
        : 'launch direction : $directionViolation';
  }
}
