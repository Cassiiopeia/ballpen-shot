import 'dart:math' as math;

import 'analysis_settings.dart';
import 'impact_candidate.dart';

/// 신뢰도 계산과 판정: 공 사라짐 0.4 + 발사 궤적 0.4 + 타구음 0.2 (무음이면 0.5 + 0.5)
abstract final class ImpactConfidenceScorer {
  // 이상이면 자동 채택
  static const double autoAcceptConfidence = 0.7;
  // 이상이면 후보 제시, 미만이면 수동
  static const double reviewConfidence = 0.4;
  // 가중치: 소리 있음 (사라짐, 궤적, 타구음), 무음 (사라짐, 궤적)
  static const double departureWeight = 0.4;
  static const double trackWeight = 0.4;
  static const double soundWeight = 0.2;
  static const double silentDepartureWeight = 0.5;
  static const double silentTrackWeight = 0.5;
  // 천천히 사라진 경우의 사라짐 점수
  static const double gradualDepartureScore = 0.5;
  // 영상 근거 없이 소리만 있는 후보의 신뢰도 상한
  static const double audioOnlyWeight = 0.2;
  // 소리만 있는 후보로 올리는 타구음 점수 하한
  static const double minimumAudioOnlyClickScore = 0.3;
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

  /// 정렬된 후보 > 판정
  static ImpactDecision decide(List<ImpactCandidate> rankedCandidates) {
    if (rankedCandidates.isEmpty) return ImpactDecision.manual;
    final double bestConfidence = rankedCandidates.first.confidence;
    if (bestConfidence >= autoAcceptConfidence) return ImpactDecision.auto;
    if (bestConfidence >= reviewConfidence) return ImpactDecision.review;
    return ImpactDecision.manual;
  }
}
