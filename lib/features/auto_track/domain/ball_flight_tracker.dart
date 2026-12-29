import 'dart:math' as math;

import 'ball_flight_chain_extender.dart';
import 'ball_flight_tracker_settings.dart';
import 'flight_hover_check.dart';
import 'heatmap_plane.dart';

/// 비행 점 1개: 프레임, 영역 좌표(px), 히트맵 확률
typedef FlightChainPoint = ({
  int frame,
  double x,
  double y,
  double probability,
});

/// 봉우리 공급 계약
abstract class FlightPeakSource {
  /// 상자 안 봉우리 (값 내림차순, 문턱 거르기 전) 또는 null (그 프레임 추론 불가: 앞뒤 프레임 없음)
  Future<List<HeatmapPeak>?> findPeaksInBox(
    int frame,
    double left,
    double top,
    double right,
    double bottom,
  );

  /// 앞으로 연장이 frame 에 도달 > 그보다 앞 프레임 자원 정리 가능 (keepThroughFrame 이하는 뒤로 연장에 필요해 유지)
  void onForwardFrameReached(int frame, {required int keepThroughFrame});
}

/// 연장 중 가설 1개: 연쇄와 앞으로 연장 연속 놓침 수
class _FlightHypothesis {
  _FlightHypothesis(this.chain);

  List<FlightChainPoint> chain;
  int forwardMissCount = 0;

  // 다음 앞으로 연장 프레임 (마지막 점 이후 놓친 프레임 다음)
  int get nextForwardFrame => chain.last.frame + forwardMissCount + 1;
}

/// 비행 점 연쇄 추적 (원본 flight_track.track / flight2_track.track, 다시 잡기·다듬기·씨앗 중복 제거·반경 증가는 base·m12 모두 꺼져 생략)
/// 씨앗 2점 > 모든 가설 한 프레임씩 함께 앞으로 연장 > 가설별 뒤로 연장 > 조명 잔상 연쇄 제외 > (점 수, 확률 합) 최대 연쇄 > 흐리면 진한 발사 연쇄로 교체
/// > (continueThroughFrame 이 있으면) 고른 연쇄가 lastFrame 까지 살아 있을 때만 그 연쇄를 같은 규칙으로 계속 앞으로 (#233)
abstract final class BallFlightTracker {
  // 연장 단계 예측 창 한 변 (원본 px)
  static const int trackWindowPixels = 288;
  // 연쇄 최소 점 수 (미만이면 빈 목록)
  static const int minimumChainPointCount = 3;
  // 흐린 긴 연쇄(튄 티·흙) 대신 고를 진한 연쇄의 조건: 최소 점 수, 평균 확률, 긴 연쇄 대비 평균 확률 배수
  static const int strongChainMinimumPointCount = 4;
  static const double strongChainMinimumProbability = 0.45;
  static const double strongChainProbabilityRatio = 2.0;

  /// 정지 공·이탈 프레임 > 비행 점 연쇄 (3점 미만이면 빈 목록)
  /// 앞으로 연장은 한 프레임씩 모든 가설을 함께 진행 (원본 가설별 순차 연장과 같은 결과, 메모리 상한)
  /// continueThroughFrame: 원본 범위(lastFrame)에서 고른 연쇄를 이어 갈 마지막 프레임 (원본 범위 결과·선택은 그대로)
  static Future<List<FlightChainPoint>> track(
    FlightPeakSource source, {
    required double restX,
    required double restY,
    required int impactFrame,
    required int lastFrame,
    required BallFlightTrackerSettings settings,
    int? continueThroughFrame,
  }) async {
    final BallFlightChainExtender extender = BallFlightChainExtender(
      source: source,
      settings: settings,
      firstFrame: impactFrame + 1,
      lastFrame: lastFrame,
    );
    final List<_FlightHypothesis> hypotheses = <_FlightHypothesis>[
      for (final List<FlightChainPoint> seed in await _findSeeds(
        source,
        restX: restX,
        restY: restY,
        impactFrame: impactFrame,
        settings: settings,
      ))
        _FlightHypothesis(seed),
    ];
    await _extendForwardInLockstep(
      hypotheses,
      extender,
      keepThroughFrame:
          impactFrame + settings.searchFrames + settings.seedMaximumFrameGap,
    );
    for (final _FlightHypothesis hypothesis in hypotheses) {
      hypothesis.chain = await extender.extendBackward(hypothesis.chain);
    }
    // 조명 잔상 연쇄는 점이 많아도 고르지 않음
    hypotheses.removeWhere(
      (_FlightHypothesis hypothesis) => FlightHoverCheck.isHoveringAfterLeap(
        hypothesis.chain,
        restX: restX,
        restY: restY,
        impactFrame: impactFrame,
      ),
    );
    final _FlightHypothesis? best = _preferStrongLaunch(
      _selectBestHypothesis(hypotheses),
      hypotheses,
    );
    if (best == null) return const <FlightChainPoint>[];
    if (continueThroughFrame != null && continueThroughFrame > lastFrame) {
      await _extendForwardInLockstep(
        <_FlightHypothesis>[best],
        BallFlightChainExtender(
          source: source,
          settings: settings,
          firstFrame: impactFrame + 1,
          lastFrame: continueThroughFrame,
        ),
        keepThroughFrame:
            impactFrame + settings.searchFrames + settings.seedMaximumFrameGap,
      );
    }
    return best.chain;
  }

  /// 씨앗 2점: 탐색 상자 안, 정지 공에서 멀어지고 방향이 이어지는 쌍 (확률 합 내림차순, 동률은 찾은 순서)
  static Future<List<List<FlightChainPoint>>> _findSeeds(
    FlightPeakSource source, {
    required double restX,
    required double restY,
    required int impactFrame,
    required BallFlightTrackerSettings settings,
  }) async {
    // 탐색 상자·문턱 float32 비교 (원본 numpy: float32 봉우리 <-> Python float)
    final double threshold = BallFlightChainExtender.roundToFloat32(
      settings.seedThreshold,
    );
    final Map<int, List<HeatmapPeak>> searchPeaksByFrame =
        <int, List<HeatmapPeak>>{};
    for (int offset = 1; offset <= settings.searchFrames; offset++) {
      final List<HeatmapPeak> peaks =
          await BallFlightChainExtender.findThresholdedPeaks(
            source,
            impactFrame + offset,
            left: BallFlightChainExtender.roundToFloat32(
              restX + settings.searchLeftOffsetPixels,
            ),
            top: BallFlightChainExtender.roundToFloat32(
              restY + settings.searchTopOffsetPixels,
            ),
            right: BallFlightChainExtender.roundToFloat32(
              restX + settings.searchRightOffsetPixels,
            ),
            bottom: BallFlightChainExtender.roundToFloat32(
              restY + settings.searchBottomOffsetPixels,
            ),
            threshold: threshold,
          );
      searchPeaksByFrame[impactFrame + offset] = peaks
          .take(settings.searchTopPeakCount)
          .toList();
    }
    final List<({List<FlightChainPoint> pair, int order})> seeds =
        <({List<FlightChainPoint> pair, int order})>[];
    for (final MapEntry<int, List<HeatmapPeak>> entry
        in searchPeaksByFrame.entries) {
      for (final HeatmapPeak first in entry.value) {
        for (int gap = 1; gap <= settings.seedMaximumFrameGap; gap++) {
          for (final HeatmapPeak second
              in searchPeaksByFrame[entry.key + gap] ?? const <HeatmapPeak>[]) {
            if (!_isSeedPair(first, second, gap, restX, restY, settings)) {
              continue;
            }
            seeds.add((
              pair: <FlightChainPoint>[
                BallFlightChainExtender.toChainPoint(entry.key, first),
                BallFlightChainExtender.toChainPoint(entry.key + gap, second),
              ],
              order: seeds.length,
            ));
          }
        }
      }
    }
    seeds.sort((left, right) {
      final int byProbability = _probabilitySum(
        right.pair,
      ).compareTo(_probabilitySum(left.pair));
      return byProbability != 0 ? byProbability : left.order - right.order;
    });
    return <List<FlightChainPoint>>[
      for (final ({List<FlightChainPoint> pair, int order}) seed in seeds)
        seed.pair,
    ];
  }

  /// 씨앗 쌍 조건 3개: 이동 속력 범위, 정지 공에서 더 멀어짐, 이탈 방향과 이동 방향 차
  static bool _isSeedPair(
    HeatmapPeak first,
    HeatmapPeak second,
    int gap,
    double restX,
    double restY,
    BallFlightTrackerSettings settings,
  ) {
    final double leaveX = first.x - restX;
    final double leaveY = first.y - restY;
    final double stepX = second.x - first.x;
    final double stepY = second.y - first.y;
    final double speed = BallFlightChainExtender.lengthOf(stepX, stepY) / gap;
    if (speed < settings.seedMinimumSpeed ||
        speed > settings.seedMaximumSpeed) {
      return false;
    }
    if (BallFlightChainExtender.lengthOf(second.x - restX, second.y - restY) <=
        BallFlightChainExtender.lengthOf(leaveX, leaveY)) {
      return false;
    }
    return BallFlightChainExtender.angleDegreesBetween(
          leaveX,
          leaveY,
          stepX,
          stepY,
        ) <=
        settings.seedMaximumAngleDegrees;
  }

  /// 앞으로 연장: 전역 프레임을 하나씩 올리며 그 프레임 차례인 모든 가설 연장 (가설별 놓침 수 따로)
  static Future<void> _extendForwardInLockstep(
    List<_FlightHypothesis> hypotheses,
    BallFlightChainExtender extender, {
    required int keepThroughFrame,
  }) async {
    if (hypotheses.isEmpty) return;
    final int maximumMissFrames = extender.settings.maximumMissFrames;
    final int startFrame = hypotheses
        .map((hypothesis) => hypothesis.nextForwardFrame)
        .reduce(math.min);
    for (int frame = startFrame; frame <= extender.lastFrame; frame++) {
      // 놓침 허용 안 남은 가설만 (모두 끝나면 종료)
      final Iterable<_FlightHypothesis> aliveHypotheses = hypotheses.where(
        (hypothesis) => hypothesis.forwardMissCount <= maximumMissFrames,
      );
      if (aliveHypotheses.isEmpty) break;
      extender.source.onForwardFrameReached(
        frame,
        keepThroughFrame: keepThroughFrame,
      );
      for (final _FlightHypothesis hypothesis in aliveHypotheses.toList()) {
        if (hypothesis.nextForwardFrame != frame) continue;
        final FlightChainPoint? best = await extender.findBestCandidate(
          hypothesis.chain,
          frame,
          1,
        );
        if (best == null) {
          hypothesis.forwardMissCount++;
        } else {
          hypothesis.forwardMissCount = 0;
          hypothesis.chain = <FlightChainPoint>[...hypothesis.chain, best];
        }
      }
    }
  }

  /// 가설을 씨앗 순서로 보며 (점 수, 확률 합) 엄격히 큰 연쇄 선택 > 3점 미만이면 null
  static _FlightHypothesis? _selectBestHypothesis(
    List<_FlightHypothesis> hypotheses,
  ) {
    _FlightHypothesis? best;
    double bestProbabilitySum = 0;
    for (final _FlightHypothesis hypothesis in hypotheses) {
      final double probabilitySum = _probabilitySum(hypothesis.chain);
      final int bestLength = best?.chain.length ?? 0;
      final bool isLonger = hypothesis.chain.length > bestLength;
      final bool isStrongerAtSameLength =
          hypothesis.chain.length == bestLength &&
          probabilitySum > bestProbabilitySum;
      if (isLonger || isStrongerAtSameLength) {
        best = hypothesis;
        bestProbabilitySum = probabilitySum;
      }
    }
    return best != null && best.chain.length >= minimumChainPointCount
        ? best
        : null;
  }

  /// 긴 연쇄가 흐리면 진한 발사 연쇄로 교체: 조건 4개 (점 수, 평균 확률, 더 일찍 출발, 더 높이 오름)
  /// 공은 숲 앞에서 몇 프레임 만에 안 보이고, 튄 티·흙은 흐린 점으로 오래 남아 점 수에서 이김
  static _FlightHypothesis? _preferStrongLaunch(
    _FlightHypothesis? longest,
    List<_FlightHypothesis> hypotheses,
  ) {
    if (longest == null) return null;
    final double requiredProbability = math.max(
      strongChainMinimumProbability,
      _meanProbability(longest.chain) * strongChainProbabilityRatio,
    );
    _FlightHypothesis? strongest;
    for (final _FlightHypothesis hypothesis in hypotheses) {
      final List<FlightChainPoint> chain = hypothesis.chain;
      if (chain.length < strongChainMinimumPointCount ||
          _meanProbability(chain) < requiredProbability ||
          chain.first.frame > longest.chain.first.frame ||
          _topY(chain) >= _topY(longest.chain)) {
        continue;
      }
      if (strongest == null ||
          _probabilitySum(chain) > _probabilitySum(strongest.chain)) {
        strongest = hypothesis;
      }
    }
    return strongest ?? longest;
  }

  static double _meanProbability(List<FlightChainPoint> chain) =>
      _probabilitySum(chain) / chain.length;

  /// 가장 높이 오른 위치 (화면 y 는 위로 갈수록 작음)
  static double _topY(List<FlightChainPoint> chain) =>
      chain.map((FlightChainPoint point) => point.y).reduce(math.min);

  static double _probabilitySum(List<FlightChainPoint> chain) => chain.fold(
    0.0,
    (double sum, FlightChainPoint point) => sum + point.probability,
  );
}
