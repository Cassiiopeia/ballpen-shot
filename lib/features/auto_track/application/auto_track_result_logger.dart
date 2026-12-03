import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';

/// 자동 감지 결과 로그: 요약 한 줄, 타구별 한 줄, 단계별 소요 시간 한 줄, 저해상도 전체 탐색 요약
abstract final class AutoTrackResultLogger {
  static const String _summaryTag = 'auto track result';
  static const String _shotTag = 'auto track shot';

  static void logWholeFrameScan({
    required int restBallCount,
    required int denseRangeCount,
    required int coarseFrameCount,
  }) {
    AppLogger.info(
      _summaryTag,
      'whole frame scan : coarseFrames=$coarseFrameCount'
      ' restBalls=$restBallCount'
      ' ranges=$denseRangeCount',
    );
  }

  static void log(AutoTrackResult autoTrackResult) {
    AppLogger.info(
      _summaryTag,
      'confirmed=${autoTrackResult.confirmedShots.length}'
      ' possible=${autoTrackResult.possibleShots.length}'
      ' fps=${autoTrackResult.framesPerSecond.toStringAsFixed(2)}',
    );
    for (final AutoTrackCandidate shot in autoTrackResult.confirmedShots) {
      AppLogger.info(_shotTag, 'confirmed ${_describe(shot)}');
    }
    for (final AutoTrackCandidate shot in autoTrackResult.possibleShots) {
      AppLogger.info(_shotTag, 'possible ${_describe(shot)}');
    }
    AppLogger.info(
      _summaryTag,
      'stage ms : ${autoTrackResult.stageMilliseconds.entries.map((MapEntry<String, int> stage) => '${stage.key}=${stage.value}').join(' ')}',
    );
  }

  static String _describe(AutoTrackCandidate shot) {
    return 'impact=${(shot.impactTime.inMilliseconds / 1000).toStringAsFixed(3)}s'
        ' confidence=${shot.confidence.toStringAsFixed(2)}'
        ' kind=${shot.kind.name}'
        ' shape=${shot.shotShape?.name ?? 'none'}'
        ' launchPoints=${shot.launchPoints.length}'
        ' points=${shot.points.length}'
        ' draft=${shot.hasTrajectoryDraft}'
        ' click=${shot.clickScore.toStringAsFixed(2)}'
        ' launchSpeed=${shot.launchSpeedMetersPerSecond?.toStringAsFixed(1) ?? 'none'}m/s'
        ' elevation=${shot.launchElevationDegrees?.toStringAsFixed(1) ?? 'none'}deg'
        ' spin=${shot.backspinRpm?.round() ?? 'none'}rpm'
        ' club=${shot.clubCategoryName ?? 'none'}'
        ' slowMotion=${shot.isSlowMotionSuspected}';
  }
}
