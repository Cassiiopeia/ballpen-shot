import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/address_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/address_window_preparer.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_shot.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';

/// 학습 모델 경로의 창 훑기 (원본 m5_test_score.window_events): 소리 점수 0.5 이상 타구음 후보 창마다 어드레스 최고 사건
abstract final class AddressWindowScanStage {
  /// 소리 점수 높은 창부터 어드레스 사건 (사건 없는 창은 버림, 소리 점수 0.5 미만 창은 보지 않음)
  static Future<List<AddressWindowEvent>> findEvents(
    BallModelReader reader,
    BallModelRuntime runtime,
    List<double> soundTimes,
    List<double> soundScores, {
    required double progressStart,
    required double progressEnd,
  }) async {
    final List<int> order =
        <int>[
          for (int index = 0; index < soundTimes.length; index++)
            if (soundScores[index] >= BallModelSettings.soundConfirmScore)
              index,
        ]..sort(
          (int first, int second) =>
              soundScores[second].compareTo(soundScores[first]),
        );
    final List<AddressWindowEvent> events = <AddressWindowEvent>[];
    final AddressWindowPreparer preparer = AddressWindowPreparer(reader);
    double windowSecondsOf(int index) =>
        soundTimes[index] - reader.videoInfo.videoStartSeconds;
    for (final (int done, int index) in order.indexed) {
      BallModelShots.beginNthWork(
        reader.run,
        AutoTrackStage.findingBall,
        start: progressStart,
        end: progressEnd,
        done: done,
        count: order.length,
        plannedUnits: BallModelShots.addressWorkUnits(
          ((BallModelSettings.windowBeforeSeconds +
                      BallModelSettings.windowAfterSeconds) *
                  reader.videoInfo.framesPerSecond)
              .round(),
        ),
      );
      // 다음 창 하나를 미리 준비 (지금 창과 겹침)
      if (done + 1 < order.length) {
        preparer.prefetch(order[done + 1], windowSecondsOf(order[done + 1]));
      }
      final AddressWindowPlan? plan = await preparer.take(
        index,
        windowSecondsOf(index),
      );
      final AddressWindowEvent? event = plan == null
          ? null
          : await AddressModelStage.analyzeWindow(
              reader,
              runtime,
              plan: plan,
              soundScore: soundScores[index],
            );
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'model window : sound t=${soundTimes[index].toStringAsFixed(2)}s'
        ' score=${soundScores[index].toStringAsFixed(3)}'
        ' > ${event == null ? 'no rest ball departure' : 'departure frame ${event.event.departureFrame} at (${event.event.x.toStringAsFixed(1)}, ${event.event.y.toStringAsFixed(1)}) rest=${event.event.score.toStringAsFixed(3)}'}',
      );
      if (event != null) events.add(event);
    }
    return events;
  }
}
