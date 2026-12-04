import 'dart:math' as math;

import 'ball_model_settings.dart';
import 'rest_ball_event_finder.dart';

/// 정지 공 한 개 (구간·창 기준 좌표 원본 px, 정지 시작 프레임)
typedef RestBallSpot = ({double x, double y, int startFrame});

/// 영상 전체 구간 계획·사건 합치기·잔존 확인 (원본: sweep.tile_starts, sweep_eval.tile_allowed·merge, m5_common.is_rest_ball_remaining)
abstract final class RestBallPersistence {
  /// 구간 시작 프레임: 1부터 40 간격, 끝 반 구간 전까지 (최소 1개)
  static List<int> sweepTileStarts(int frameCount) => <int>[
    for (
      int start = 1;
      start < math.max(2, frameCount - BallModelSettings.sweepTileFrames ~/ 2);
      start += BallModelSettings.sweepTileStepFrames
    )
      start,
  ];

  /// 구간 이탈 허용 범위: 정지 K 프레임 뒤 ~ 재등장 확인 여유 앞 (마지막 구간은 끝까지)
  static ({int first, int last}) sweepTileAllowed(
    List<int> frames, {
    required bool isLastTile,
  }) {
    final int tail = isLastTile ? 0 : BallModelSettings.sweepTailFrames;
    return (
      first:
          frames[math.min(RestBallEventFinder.restFrames, frames.length - 1)],
      last: frames[math.max(0, frames.length - 1 - tail)],
    );
  }

  /// ±3 프레임 안 같은 사건은 정지 점수 높은 것 1개 (점수 내림차순 결과)
  static List<T> mergeSweepEvents<T>(
    List<T> events, {
    required int Function(T event) departureOf,
    required double Function(T event) scoreOf,
  }) {
    // 점수 같으면 입력 순서 유지 (원본 sorted 안정 정렬)
    final List<(int, T)> sorted = events.indexed.toList()
      ..sort((first, second) {
        final int byScore = scoreOf(second.$2).compareTo(scoreOf(first.$2));
        return byScore != 0 ? byScore : first.$1.compareTo(second.$1);
      });
    final List<T> kept = <T>[];
    for (final (_, T event) in sorted) {
      if (kept.every(
        (T other) =>
            (departureOf(event) - departureOf(other)).abs() >
            BallModelSettings.sweepMergeFrames,
      )) {
        kept.add(event);
      }
    }
    return kept;
  }

  /// 이탈 뒤 (이탈, 이탈 + P초] 에 시작한 정지 공이 30px 안에 있으면 남은 공 (타격 아님)
  static bool isRestBallRemaining({
    required int departureFrame,
    required double x,
    required double y,
    required List<RestBallSpot> rests,
    required double framesPerSecond,
    required double persistSeconds,
  }) {
    final double limit = departureFrame + persistSeconds * framesPerSecond;
    return rests.any(
      (RestBallSpot rest) =>
          departureFrame < rest.startFrame &&
          rest.startFrame <= limit &&
          math.sqrt(math.pow(rest.x - x, 2) + math.pow(rest.y - y, 2)) <=
              BallModelSettings.persistPixels,
    );
  }
}
