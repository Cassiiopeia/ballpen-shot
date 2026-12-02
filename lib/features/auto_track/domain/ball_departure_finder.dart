import 'dart:typed_data';

import 'analysis_settings.dart';
import 'ball_presence_meter.dart';
import 'rest_ball.dart';

/// 거친 탐색에서 찾은 사라짐: 어느 표본 사이에서 공이 없어졌는지와 정지 때 기준값
class CoarseDeparture {
  const CoarseDeparture({
    required this.restBall,
    required this.presenceBaseline,
    required this.surroundingsBefore,
    required this.firstMissingCoarseIndex,
  });

  final RestBall restBall;
  // 정지 구간의 존재 정도 중앙값 (정규화 기준)
  final double presenceBaseline;
  // 정지 구간의 공 주변 바닥 밝기
  final double surroundingsBefore;
  // 공이 처음 안 보인 거친 표본 (직전 표본까지는 있었음)
  final int firstMissingCoarseIndex;
}

/// 촘촘한 탐색에서 찾은 임팩트 프레임과 갑자기 사라졌는지 여부
class DenseDeparture {
  const DenseDeparture({required this.impactIndex, required this.isAbrupt});

  // 촘촘한 프레임 목록 안 위치
  final int impactIndex;
  final bool isAbrupt;
}

/// 공이 사라져 돌아오지 않는 시점 찾기 (잠깐 가려진 경우 제외)
/// 조건 2개: 갑자기 사라짐(타구는 1~2프레임), 공 주변 바닥 밝기가 전후로 같음(가림 제외)
abstract final class BallDepartureFinder {
  // 없어진 것으로 보는 존재 정도 (정지 때 대비 비율)
  static const double missingPresenceRatio = 0.5;
  // 온전히 있는 것으로 보는 존재 정도 (정지 때 대비 비율)
  static const double intactPresenceRatio = 0.9;
  // 유지 구간에서 없어진 프레임 비율 하한
  static const double minimumMissingShare = 0.9;
  // 공이 떠난 뒤 주변 바닥 밝기 허용 변화 (회색 단계)
  static const double maximumSurroundingsChange = 20;
  // 노출 중 일부만 움직인 프레임까지 거슬러 올라가는 최대 프레임 수
  static const int maximumWalkBackFrames = 2;

  /// 거친 표본에서 사라짐 찾기. 없거나 주변 바닥이 달라졌으면 null
  /// series는 정지 구간 끝 주변만 잰 것: 앞쪽 baselineFrameCount개는 공이 온전히 있던 표본
  /// (어드레스 때는 클럽 헤드가 공 옆에 있어 주변 밝기가 다르므로 사라지기 직전을 기준으로 삼음)
  static CoarseDeparture? findCoarse({
    required BallPresenceSeries series,
    required RestBall restBall,
    required int seriesStartCoarseIndex,
    required int baselineFrameCount,
    required AnalysisSettings settings,
  }) {
    final double baseline = _clampBaseline(
      _median(series.presence, 0, baselineFrameCount),
    );
    final double surroundingsBefore = _median(
      series.surroundings,
      0,
      baselineFrameCount,
    );
    final int frameCount = series.presence.length;
    for (
      int frameIndex = baselineFrameCount;
      frameIndex < frameCount - 1;
      frameIndex++
    ) {
      final int holdEnd = _min(
        frameIndex + settings.coarseDepartureHoldFrames,
        frameCount,
      );
      if (!_isMissingSustained(
        series.presence,
        baseline,
        frameIndex,
        holdEnd,
      )) {
        continue;
      }
      final double surroundingsAfter = _median(
        series.surroundings,
        frameIndex + 1 < holdEnd ? frameIndex + 1 : frameIndex,
        holdEnd,
      );
      if ((surroundingsAfter - surroundingsBefore).abs() >
          maximumSurroundingsChange) {
        return null;
      }
      return CoarseDeparture(
        restBall: restBall,
        presenceBaseline: baseline,
        surroundingsBefore: surroundingsBefore,
        firstMissingCoarseIndex: seriesStartCoarseIndex + frameIndex,
      );
    }
    return null;
  }

  /// 전 프레임에서 임팩트 프레임 찾기. 없거나 주변 바닥이 달라졌으면 null
  static DenseDeparture? findDense({
    required BallPresenceSeries series,
    required CoarseDeparture coarseDeparture,
    required AnalysisSettings settings,
  }) {
    final double baseline = coarseDeparture.presenceBaseline;
    final int frameCount = series.presence.length;
    for (
      int frameIndex = 0;
      frameIndex + AnalysisSettings.minimumDepartureHoldFrames <= frameCount;
      frameIndex++
    ) {
      final int holdEnd = _min(
        frameIndex + settings.departureHoldFrames,
        frameCount,
      );
      if (!_isMissingSustained(
        series.presence,
        baseline,
        frameIndex,
        holdEnd,
      )) {
        continue;
      }
      int impactIndex = frameIndex;
      for (int step = 0; step < maximumWalkBackFrames; step++) {
        if (impactIndex > 0 &&
            series.presence[impactIndex - 1] / baseline < intactPresenceRatio) {
          impactIndex--;
        }
      }
      final bool isAbrupt =
          impactIndex > 0 &&
          series.presence[impactIndex - 1] / baseline >= intactPresenceRatio;
      final int afterStart = _min(impactIndex + 2, holdEnd - 1);
      final double surroundingsAfter = _median(
        series.surroundings,
        afterStart,
        holdEnd,
      );
      if ((surroundingsAfter - coarseDeparture.surroundingsBefore).abs() >
          maximumSurroundingsChange) {
        return null;
      }
      return DenseDeparture(impactIndex: impactIndex, isAbrupt: isAbrupt);
    }
    return null;
  }

  /// 이 프레임부터 유지 구간 끝까지 대부분 없어진 상태인지
  static bool _isMissingSustained(
    Float64List presence,
    double baseline,
    int startIndex,
    int endIndex,
  ) {
    if (presence[startIndex] / baseline >= missingPresenceRatio) return false;
    int missingCount = 0;
    for (int frameIndex = startIndex; frameIndex < endIndex; frameIndex++) {
      if (presence[frameIndex] / baseline < missingPresenceRatio) {
        missingCount++;
      }
    }
    return missingCount / (endIndex - startIndex) >= minimumMissingShare;
  }

  // 정규화 기준 하한 (0으로 나눔 방지)
  static double _clampBaseline(double baseline) => baseline < 1 ? 1 : baseline;

  static int _min(int first, int second) => first < second ? first : second;

  static double _median(Float64List values, int startIndex, int endIndex) {
    final List<double> sorted = values.sublist(startIndex, endIndex)..sort();
    final int middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }
}
