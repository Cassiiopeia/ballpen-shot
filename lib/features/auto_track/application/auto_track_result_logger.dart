import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';

/// 자동 감지 결과 로그 (기기 확인용, 릴리스 빌드에서는 출력 없음)
abstract final class AutoTrackResultLogger {
  /// 디버그 빌드에서만: 요약 한 줄, 타구별 한 줄, 단계별 소요 시간 한 줄
  static void log(
    AutoTrackResult result, {
    required int restBallCount,
    required int denseRangeCount,
    required int coarseFrameCount,
  }) {
    if (!kDebugMode) return;
    debugPrint(
      '[auto track] confirmed=${result.confirmedShots.length}'
      ' possible=${result.possibleShots.length}'
      ' fps=${result.framesPerSecond.toStringAsFixed(2)}'
      ' coarseFrames=$coarseFrameCount'
      ' restBalls=$restBallCount'
      ' ranges=$denseRangeCount',
    );
    for (final AutoTrackCandidate shot in <AutoTrackCandidate>[
      ...result.confirmedShots,
      ...result.possibleShots,
    ]) {
      debugPrint(
        '[auto track] shot impact=${(shot.impactTime.inMilliseconds / 1000).toStringAsFixed(3)}s'
        ' confidence=${shot.confidence.toStringAsFixed(2)}'
        ' kind=${shot.kind.name}'
        ' launchPoints=${shot.launchPoints.length}'
        ' points=${shot.points.length}'
        ' draft=${shot.hasTrajectoryDraft}'
        ' click=${shot.clickScore.toStringAsFixed(2)}'
        ' launchSpeed=${shot.launchSpeedMetersPerSecond?.toStringAsFixed(1) ?? 'none'}m/s'
        ' elevation=${shot.launchElevationDegrees?.toStringAsFixed(1) ?? 'none'}deg'
        ' spin=${shot.backspinRpm?.round() ?? 'none'}rpm'
        ' club=${shot.clubCategoryName ?? 'none'}'
        ' slowMotion=${shot.isSlowMotionSuspected}',
      );
    }
    debugPrint(
      '[auto track] stage ms : ${result.stageMilliseconds.entries.map((MapEntry<String, int> stage) => '${stage.key}=${stage.value}').join(' ')}',
    );
  }
}
