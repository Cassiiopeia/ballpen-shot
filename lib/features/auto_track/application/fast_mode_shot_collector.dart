import 'package:ballpen_shot/features/auto_track/application/address_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/address_window_preparer.dart';
import 'package:ballpen_shot/features/auto_track/application/address_window_scan_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_flight_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_shot.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_persist_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/draft_shot_publisher.dart';
import 'package:ballpen_shot/features/auto_track/application/sound_analysis_stage.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_event_key.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_shot_decider.dart';

/// 빠르게 사건 모음 결과: 판정 전 사건(비행 없음), 모으는 중에 추적한 확정 사건의 비행
typedef FastModeShots = ({
  List<BallModelShot> shots,
  Map<BallModelEventKey, BallFlightTrack> flightByKey,
});

/// 빠르게 사건 모음 (원본 m5_test_score.decide_fast, #314 깊이 우선): 소리 점수 높은 창부터 하나씩
/// 창 사건 > 이탈 뒤 잔존 확인(빠르게 2초) > 확정이 정해진 사건은 바로 비행 추적 + 초안 내보내기
class FastModeShotCollector {
  FastModeShotCollector._({
    required this.reader,
    required this.runtime,
    required this.sound,
    required this.soundTimes,
    required this.soundScores,
    required this.restBallCheckSeconds,
  });

  // 창 한 칸의 진행률 몫: 창 탐색, 잔존 확인 (나머지는 비행 추적)
  static const double _windowShare = 0.22;
  static const double _persistShare = 0.19;

  final BallModelReader reader;
  final BallModelRuntime runtime;
  final SoundAnalysis sound;
  final List<double> soundTimes;
  final List<double> soundScores;
  final double restBallCheckSeconds;

  final Map<BallModelEventKey, BallModelShot> _pool =
      <BallModelEventKey, BallModelShot>{};
  final Map<BallModelEventKey, BallFlightTrack> _flightByKey =
      <BallModelEventKey, BallFlightTrack>{};
  late final DraftShotPublisher _publisher = DraftShotPublisher(
    run: reader.run,
    videoInfo: reader.videoInfo,
  );

  static Future<FastModeShots> collect(
    BallModelReader reader,
    BallModelRuntime runtime,
    SoundAnalysis sound,
    List<double> soundTimes,
    List<double> soundScores, {
    required double progressStart,
    required double progressEnd,
    required double restBallCheckSeconds,
  }) async {
    final FastModeShotCollector collector = FastModeShotCollector._(
      reader: reader,
      runtime: runtime,
      sound: sound,
      soundTimes: soundTimes,
      soundScores: soundScores,
      restBallCheckSeconds: restBallCheckSeconds,
    );
    await collector._processWindows(progressStart, progressEnd);
    return (
      shots: collector._pool.values.toList(),
      flightByKey: collector._flightByKey,
    );
  }

  /// 창마다: 어드레스 사건 > 잔존 확인 > 확정이 정해진 사건 비행 추적
  Future<void> _processWindows(double progressStart, double progressEnd) async {
    final List<int> order = AddressWindowScanStage.rankWindows(soundScores);
    final AddressWindowPreparer preparer = AddressWindowPreparer(reader);
    for (int position = 0; position < order.length; position++) {
      double toProgress(double windowShare) => BallModelShots.progressBetween(
        progressStart,
        progressEnd,
        (position + windowShare) / order.length,
      );
      reader.run.beginWork(
        AutoTrackStage.findingBall,
        start: toProgress(0),
        end: toProgress(_windowShare),
        plannedUnits: AddressWindowScanStage.windowWorkUnits(
          reader.videoInfo.framesPerSecond,
        ),
      );
      final AddressWindowEvent? event = await reader.run.timeStage(
        'modelAddress',
        () => AddressWindowScanStage.scanWindow(
          reader,
          runtime,
          preparer,
          order: order,
          position: position,
          soundTimes: soundTimes,
          soundScores: soundScores,
        ),
      );
      if (event != null) {
        await _addIfBallLeft(
          event,
          progressStart: toProgress(_windowShare),
          progressEnd: toProgress(_windowShare + _persistShare),
        );
      }
      await _trackSettledShots(
        highestRemainingSoundScore: position + 1 < order.length
            ? soundScores[order[position + 1]]
            : null,
        progressStart: toProgress(_windowShare + _persistShare),
        progressEnd: toProgress(1),
      );
    }
  }

  /// 이탈 뒤 공이 남지 않은 사건만 모음 (같은 사건은 먼저 들어온 쪽)
  Future<void> _addIfBallLeft(
    AddressWindowEvent windowEvent, {
    required double progressStart,
    required double progressEnd,
  }) async {
    final BallModelEventKey key = BallModelEventKey.of(windowEvent.event);
    if (_pool.containsKey(key)) return;
    reader.run.beginWork(
      AutoTrackStage.confirmingImpact,
      start: progressStart,
      end: progressEnd,
      plannedUnits: BallModelShots.addressWorkUnits(
        (restBallCheckSeconds * reader.videoInfo.framesPerSecond).round(),
      ),
    );
    final bool isRemaining = await reader.run.timeStage(
      'modelPersist',
      () => BallPersistStage.isBallRemaining(
        reader,
        runtime,
        departureFrame: windowEvent.event.departureFrame,
        spot: (x: windowEvent.event.x, y: windowEvent.event.y),
        soundSeconds: <double>[
          for (final double time in soundTimes)
            time - reader.videoInfo.videoStartSeconds,
        ],
        persistSeconds: restBallCheckSeconds,
      ),
    );
    if (isRemaining) {
      BallModelShots.logDropped(windowEvent);
      return;
    }
    _pool[key] = BallModelShots.toShot(
      windowEvent,
      BallFlightModelStage.noFlight,
      isWindowEvent: true,
    );
  }

  /// 남은 창이 판정을 바꿀 수 없는 확정 사건 > 비행 추적(한 번) > 초안
  Future<void> _trackSettledShots({
    required double? highestRemainingSoundScore,
    required double progressStart,
    required double progressEnd,
  }) async {
    final Set<BallModelEvent> settled =
        BallModelShotDecider.findSettledConfirmed(<BallModelEvent>[
          for (final BallModelShot shot in _pool.values) shot.signals,
        ], highestRemainingSoundScore: highestRemainingSoundScore);
    final List<MapEntry<BallModelEventKey, BallModelShot>> pending =
        <MapEntry<BallModelEventKey, BallModelShot>>[
          for (final MapEntry<BallModelEventKey, BallModelShot> entry
              in _pool.entries)
            if (settled.contains(entry.value.signals) &&
                !_flightByKey.containsKey(entry.key))
              entry,
        ];
    for (final (int done, MapEntry<BallModelEventKey, BallModelShot> entry)
        in pending.indexed) {
      BallModelShots.beginNthWork(
        reader.run,
        AutoTrackStage.confirmingImpact,
        start: progressStart,
        end: progressEnd,
        done: done,
        count: pending.length,
        plannedUnits: BallModelShots.flightWorkUnits,
      );
      final AddressWindowEvent windowEvent = entry.value.windowEvent;
      final BallFlightTrack flight = await BallModelShots.trackFlight(
        reader,
        runtime,
        windowEvent,
      );
      _flightByKey[entry.key] = flight;
      _publisher.publish(
        BallModelShots.toCandidate(
          BallModelShots.toShot(windowEvent, flight, isWindowEvent: true),
          BallModelVerdict.confirmed,
          sound,
          reader,
        ),
      );
    }
  }
}
