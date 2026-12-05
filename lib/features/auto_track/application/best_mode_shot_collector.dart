import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/address_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/address_sweep_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/address_window_scan_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_flight_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_shot.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_event_key.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_persistence.dart';

/// 최고 정확도 사건 모음 (원본 m5_test_score.run_videos best): 구간 사건 > 창 사건 > 구간 사건 비행 > 같은 사건 1개
/// 진행률: 구간 [시작, 구간 끝] > 창 [구간 끝, 창 끝] > 비행 [창 끝, 끝]
/// 잔존 확인 길이: 가장 정확하게 20초 (직접 설정에서 2초 가능)
abstract final class BestModeShotCollector {
  static Future<List<BallModelShot>> collect(
    BallModelReader reader,
    BallModelRuntime runtime,
    List<double> soundTimes,
    List<double> soundScores, {
    required double progressStart,
    required double sweepProgressEnd,
    required double windowProgressEnd,
    required double progressEnd,
    required double restBallCheckSeconds,
  }) async {
    final SweepResult sweep = await _scanSweep(
      reader,
      runtime,
      soundTimes,
      soundScores,
      progressStart: progressStart,
      progressEnd: sweepProgressEnd,
      restBallCheckSeconds: restBallCheckSeconds,
    );
    final List<AddressWindowEvent> windowEvents = await reader.run.timeStage(
      'modelAddress',
      () => AddressWindowScanStage.findEvents(
        reader,
        runtime,
        soundTimes,
        soundScores,
        progressStart: sweepProgressEnd,
        progressEnd: windowProgressEnd,
      ),
    );
    final Map<BallModelEventKey, BallFlightTrack> flightByKey =
        await _trackSweepFlights(
          reader,
          runtime,
          sweep,
          progressStart: windowProgressEnd,
          progressEnd: progressEnd,
        );
    final Map<BallModelEventKey, BallModelShot> pool = _poolSweepEvents(
      sweep,
      flightByKey,
    );
    _addWindowEvents(pool, windowEvents, sweep, reader, restBallCheckSeconds);
    return pool.values.toList();
  }

  /// 영상 전체 구간 (소리 점수 = 이탈을 덮는 타구음 후보 최고)
  static Future<SweepResult> _scanSweep(
    BallModelReader reader,
    BallModelRuntime runtime,
    List<double> soundTimes,
    List<double> soundScores, {
    required double progressStart,
    required double progressEnd,
    required double restBallCheckSeconds,
  }) async {
    final double framesPerSecond = reader.videoInfo.framesPerSecond;
    final List<double> windowSeconds = <double>[
      for (final double time in soundTimes)
        time - reader.videoInfo.videoStartSeconds,
    ];
    final SweepResult sweep = await reader.run.timeStage(
      'modelSweep',
      () => AddressSweepStage.scan(
        reader,
        runtime,
        soundSupportOf: (int departureFrame) => BallModelSoundSupport.scoreOf(
          departureFrame,
          windowSeconds,
          soundScores,
          framesPerSecond,
        ),
        soundSeconds: windowSeconds,
        progressStart: progressStart,
        progressEnd: progressEnd,
        persistSeconds: restBallCheckSeconds,
      ),
    );
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'model sweep : soundModeEvents=${sweep.soundModeEvents.length}'
      ' silentModeEvents=${sweep.silentModeEvents.length}'
      ' rests=${sweep.soundModeRests.length}',
    );
    return sweep;
  }

  /// 구간 사건 비행 추적 (소리 모드 세트 먼저, 남은 공·같은 사건 제외)
  static Future<Map<BallModelEventKey, BallFlightTrack>> _trackSweepFlights(
    BallModelReader reader,
    BallModelRuntime runtime,
    SweepResult sweep, {
    required double progressStart,
    required double progressEnd,
  }) async {
    final Map<BallModelEventKey, BallFlightTrack> flightByKey =
        <BallModelEventKey, BallFlightTrack>{};
    final List<SweepEvent> sweepEvents = <SweepEvent>[
      ...sweep.soundModeEvents,
      ...sweep.silentModeEvents,
    ];
    for (final (int done, SweepEvent sweepEvent) in sweepEvents.indexed) {
      final BallModelEventKey key = BallModelEventKey.of(
        sweepEvent.windowEvent.event,
      );
      if (sweepEvent.isBallRemaining || flightByKey.containsKey(key)) continue;
      BallModelShots.beginNthWork(
        reader.run,
        AutoTrackStage.confirmingImpact,
        start: progressStart,
        end: progressEnd,
        done: done,
        count: sweepEvents.length,
        plannedUnits: BallModelShots.flightWorkUnits,
      );
      flightByKey[key] = await BallModelShots.trackFlight(
        reader,
        runtime,
        sweepEvent.windowEvent,
      );
    }
    return flightByKey;
  }

  /// 구간 사건 > 같은 사건 1개 (소리 모드 세트는 소리 있는 사건만, 남은 공 제외)
  static Map<BallModelEventKey, BallModelShot> _poolSweepEvents(
    SweepResult sweep,
    Map<BallModelEventKey, BallFlightTrack> flightByKey,
  ) {
    final Map<BallModelEventKey, BallModelShot> pool =
        <BallModelEventKey, BallModelShot>{};
    for (final (List<SweepEvent> events, bool isSoundMode)
        in <(List<SweepEvent>, bool)>[
          (sweep.soundModeEvents, true),
          (sweep.silentModeEvents, false),
        ]) {
      for (final SweepEvent sweepEvent in events) {
        if (sweepEvent.isBallRemaining) continue;
        final BallModelEventKey key = BallModelEventKey.of(
          sweepEvent.windowEvent.event,
        );
        final BallModelShot shot = BallModelShots.toShot(
          sweepEvent.windowEvent,
          flightByKey[key] ?? BallFlightModelStage.noFlight,
          isWindowEvent: false,
        );
        if (isSoundMode && !shot.signals.hasSound) continue;
        final BallModelShot? kept = pool[key];
        if (kept == null || BallModelShots.hasStrongerSignals(shot, kept)) {
          pool[key] = shot;
        }
      }
    }
    return pool;
  }

  /// 창 사건: 잔존 확인은 구간 정지 공(소리 모드 τ_rest), 같은 사건이 이미 있으면 그대로
  static void _addWindowEvents(
    Map<BallModelEventKey, BallModelShot> pool,
    List<AddressWindowEvent> windowEvents,
    SweepResult sweep,
    BallModelReader reader,
    double restBallCheckSeconds,
  ) {
    for (final AddressWindowEvent windowEvent in windowEvents) {
      if (RestBallPersistence.isRestBallRemaining(
        departureFrame: windowEvent.event.departureFrame,
        x: windowEvent.event.x,
        y: windowEvent.event.y,
        rests: sweep.soundModeRests,
        framesPerSecond: reader.videoInfo.framesPerSecond,
        persistSeconds: restBallCheckSeconds,
      )) {
        BallModelShots.logDropped(windowEvent);
        continue;
      }
      pool.putIfAbsent(
        BallModelEventKey.of(windowEvent.event),
        () => BallModelShots.toShot(
          windowEvent,
          BallFlightModelStage.noFlight,
          isWindowEvent: true,
        ),
      );
    }
  }
}
