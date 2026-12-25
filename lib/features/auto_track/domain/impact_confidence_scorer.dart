import 'dart:math' as math;

import 'analysis_settings.dart';
import 'impact_candidate.dart';
import 'impact_sound_finder.dart';
import 'launch_direction_prior.dart';
import 'rest_object_judge.dart';

/// 신뢰도 계산과 판정: 영상 점수(공 사라짐 0.5 + 발사 궤적 0.5) + 타구음 가산 (최대 +0.15) > 공이 아닌 정지 물체는 상한
/// 타구음은 시각이 맞을 때 가산만 하고 확정 조건·강등에는 쓰지 않음 (소리 없는 영상도 영상만으로 확정)
abstract final class ImpactConfidenceScorer {
  // 이상이면 확인된 타구 (궤적을 바로 만듦)
  static const double autoAcceptConfidence = 0.7;
  // 이상이면 후보로 표시, 미만이면 버림
  // (공이 사라지기만 하고 궤적이 없는 0.5는 클럽 헤드 반사광 같은 오검출이 많아 제외)
  static const double reviewConfidence = 0.55;
  // 이상이면 "의미 있는 타구음 후보" (무음 트랙·바람 소리만 있는 영상과 구분)
  static const double meaningfulClickScore = 0.2;
  // 궤적 없는 후보(ballMoved)를 확정으로 올리는 타구음 점수 하한
  static const double soundSupportedClickScore = 0.5;
  // 영상 점수 가중치: 사라짐, 궤적
  static const double departureWeight = 0.5;
  static const double trackWeight = 0.5;
  // 타구음 가산 최대치 (시각이 맞는 타구음 점수 1.0일 때)
  static const double soundBonusWeight = 0.15;
  // 천천히 사라진 경우의 사라짐 점수
  static const double gradualDepartureScore = 0.5;
  // 슬로모션 의심 후보의 신뢰도 상한 (자동 채택하지 않고 후보로 제시)
  static const double slowMotionConfidenceCap = 0.65;
  // 공이 아닌 정지 물체의 신뢰도 상한 (후보 기준 미만이라 버림)
  static const double rejectedRestObjectConfidenceCap = 0.5;
  // 같은 순간으로 보는 후보 간격 (초)
  static const double sameMomentSeconds = 0.1;

  /// 타구음 후보 중 의미 있는 것이 하나라도 있는가 (트랙 유무가 아니라 소리 내용 기준)
  static bool hasMeaningfulSoundCandidate(
    List<SoundTransient> soundTransients,
  ) => soundTransients.any(
    (SoundTransient transient) => transient.clickScore >= meaningfulClickScore,
  );

  /// 발사 궤적 점수 0..1 (갑자기 사라지고, 충분히 빠르고, 최소 점 수 이상일 때만)
  static double scoreTrack({
    required int trackPointCount,
    required bool isAbrupt,
    required bool isFastEnough,
    required AnalysisSettings settings,
  }) {
    if (!isAbrupt ||
        !isFastEnough ||
        trackPointCount < AnalysisSettings.minimumTrackPointCount) {
      return 0;
    }
    return math.min(1, trackPointCount / settings.fullTrackPointCount);
  }

  /// 영상 점수 + 시각이 맞는 타구음 가산 (타구음이 없거나 안 맞으면 가산 0, 감점 없음)
  static double scoreCandidate({
    required bool isAbrupt,
    required double trackScore,
    required double clickScore,
    bool isSlowMotionSuspected = false,
  }) {
    final double departureScore = isAbrupt ? 1 : gradualDepartureScore;
    final double videoScore =
        departureWeight * departureScore + trackWeight * trackScore;
    final double confidence = math.min(
      1,
      videoScore + soundBonusWeight * clickScore,
    );
    return isSlowMotionSuspected
        ? math.min(confidence, slowMotionConfidenceCap)
        : confidence;
  }

  /// 공이 아닌 정지 물체의 후보 > 신뢰도 상한
  /// 발사 궤적: 몸·클럽·배경을 공으로 본 것이라 버림, 시각이 맞는 타구음이 있으면 후보까지만
  /// 사라지기만 함: 하늘·구름과 옷 위 무늬만 버림 (발 움직임은 타구음과 함께면 타구 시각의 근거)
  static double capForRestObject({
    required double confidence,
    required bool isLaunch,
    required double clickScore,
    required RestObjectJudgement restObject,
  }) {
    if (!isLaunch) {
      return restObject.kind == RestObjectKind.background ||
              restObject.isMarkOnDarkClothing
          ? math.min(confidence, rejectedRestObjectConfidenceCap)
          : confidence;
    }
    if (!restObject.isRejectedAsBall) return confidence;
    return math.min(
      confidence,
      clickScore >= soundSupportedClickScore
          ? slowMotionConfidenceCap
          : rejectedRestObjectConfidenceCap,
    );
  }

  /// 기준 정지 공 우선, 그 안에서 신뢰도 높은 순 정렬 > 같은 순간의 후보는 하나만
  static List<ImpactCandidate> rankCandidates(
    List<ImpactCandidate> candidates,
  ) {
    final List<ImpactCandidate> sorted = List<ImpactCandidate>.of(candidates)
      ..sort((ImpactCandidate first, ImpactCandidate second) {
        if (first.isWeakRestBall != second.isWeakRestBall) {
          return first.isWeakRestBall ? 1 : -1;
        }
        return second.confidence.compareTo(first.confidence);
      });
    final List<ImpactCandidate> distinct = <ImpactCandidate>[];
    for (final ImpactCandidate candidate in sorted) {
      final bool isSameMomentKept = distinct.any(
        (ImpactCandidate kept) =>
            (kept.timeSeconds - candidate.timeSeconds).abs() <=
            sameMomentSeconds,
      );
      if (!isSameMomentKept) distinct.add(candidate);
    }
    return distinct;
  }

  /// 확인된 타구: 영상만으로 확정하는 경로와 타구음이 받쳐 주는 경로 (타구음 없음·불일치는 강등 근거가 아님)
  /// 경로 3개: 원본 해상도 발밑 영역의 사라짐 확인 / 발사 궤적(방향 조건 포함) / 궤적 없이 갑자기 사라짐 + 시각이 맞는 타구음
  /// 약한 근거의 정지 공, 미덥지 않은 대체 타구는 모든 경로에서 제외
  static bool isConfirmedShot(ImpactCandidate candidate) =>
      !candidate.isWeakRestBall &&
      !candidate.isDoubtfulFallback &&
      (candidate.isFootRegionVerified ||
          isLaunchConfirmed(candidate) ||
          isMovedConfirmedBySound(candidate));

  /// 영상 경로: 발사 궤적 + 건전성 통과 + 발사 방향 사전 조건 통과
  static bool isLaunchConfirmed(ImpactCandidate candidate) =>
      candidate.kind == ImpactCandidateKind.ballLaunch &&
      candidate.confidence >= autoAcceptConfidence &&
      !(candidate.trajectorySanity?.isDemoted ?? false) &&
      LaunchDirectionPrior.isPlausible(candidate);

  /// 궤적은 못 잡았지만 공이 갑자기 사라지고 시각이 맞는 타구음이 받쳐 줌 (가산 근거가 확정을 올리는 경우만)
  /// 실영상 일본 필드 17개: 타구음 0.5 이상 ballMoved 5건 모두 실제 타구
  static bool isMovedConfirmedBySound(ImpactCandidate candidate) =>
      candidate.kind == ImpactCandidateKind.ballMoved &&
      candidate.confidence >= reviewConfidence &&
      candidate.clickScore >= soundSupportedClickScore;
}
