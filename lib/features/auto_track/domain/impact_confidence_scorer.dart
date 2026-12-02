import 'dart:math' as math;

import 'analysis_settings.dart';
import 'impact_candidate.dart';
import 'launch_direction_prior.dart';

/// 신뢰도 계산과 판정: 공 사라짐 0.4 + 발사 궤적 0.4 + 타구음 0.2 (무음이면 0.5 + 0.5)
abstract final class ImpactConfidenceScorer {
  // 이상이면 확인된 타구 (궤적을 바로 만듦)
  static const double autoAcceptConfidence = 0.7;
  // 이상이면 후보로 표시, 미만이면 버림
  // (공이 사라지기만 하고 소리도 궤적도 없는 0.4는 클럽 헤드 반사광 같은 오검출이 많아 제외)
  static const double reviewConfidence = 0.45;
  // 소리가 있는 영상에서 확인된 타구의 타구음 점수 하한
  // 연습장 실영상 진짜 타구 1.0, 클럽 흔들기 오검출 0.0 (폰 JPEG 조건)
  static const double minimumConfirmedClickScore = 0.5;
  // 가중치: 소리 있음 (사라짐, 궤적, 타구음), 무음 (사라짐, 궤적)
  static const double departureWeight = 0.4;
  static const double trackWeight = 0.4;
  static const double soundWeight = 0.2;
  static const double silentDepartureWeight = 0.5;
  static const double silentTrackWeight = 0.5;
  // 천천히 사라진 경우의 사라짐 점수
  static const double gradualDepartureScore = 0.5;
  // 슬로모션 의심 후보의 신뢰도 상한 (자동 채택하지 않고 후보로 제시)
  static const double slowMotionConfidenceCap = 0.65;
  // 같은 순간으로 보는 후보 간격 (초)
  static const double sameMomentSeconds = 0.1;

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

  static double scoreCandidate({
    required bool hasAudio,
    required bool isAbrupt,
    required double trackScore,
    required double clickScore,
    bool isSlowMotionSuspected = false,
  }) {
    final double departureScore = isAbrupt ? 1 : gradualDepartureScore;
    final double confidence = hasAudio
        ? departureWeight * departureScore +
              trackWeight * trackScore +
              soundWeight * clickScore
        : silentDepartureWeight * departureScore +
              silentTrackWeight * trackScore;
    return isSlowMotionSuspected
        ? math.min(confidence, slowMotionConfidenceCap)
        : confidence;
  }

  /// 신뢰도 높은 순 정렬 > 같은 순간의 후보는 하나만
  static List<ImpactCandidate> rankCandidates(
    List<ImpactCandidate> candidates,
  ) {
    final List<ImpactCandidate> sorted = List<ImpactCandidate>.of(candidates)
      ..sort(
        (ImpactCandidate first, ImpactCandidate second) =>
            second.confidence.compareTo(first.confidence),
      );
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

  /// 확인된 타구: 발사 궤적 + 신뢰도 자동 채택 기준 이상 + (소리가 있으면) 타구음 일치 + 궤적 건전성 통과
  /// + 발사 방향 사전 조건 통과 (몸·클럽 쪽으로 가는 움직임은 후보로 내림)
  /// 타구음이 안 맞으면 후보로 내림 (사람 걸음·클럽 흔들기 오검출은 소리 점수 0)
  static bool isConfirmedShot(ImpactCandidate candidate) =>
      candidate.kind == ImpactCandidateKind.ballLaunch &&
      candidate.confidence >= autoAcceptConfidence &&
      !(candidate.trajectorySanity?.isDemoted ?? false) &&
      LaunchDirectionPrior.isPlausible(candidate) &&
      (!candidate.hasAudio ||
          candidate.clickScore >= minimumConfirmedClickScore);
}
