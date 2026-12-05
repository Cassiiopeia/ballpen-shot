import 'package:ballpen_shot/features/auto_track/application/address_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/address_window_preparer.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_shot.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_change_gate.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_event_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_persistence.dart';

/// 구간 사건 하나: 사건(구간 첫 프레임 기준 좌표, 소리 점수 = 이탈을 덮는 타구음 후보 최고), 잔존 확인 결과
typedef SweepEvent = ({AddressWindowEvent windowEvent, bool isBallRemaining});

/// 영상 전체 구간 결과: 문턱 세트별 사건 (소리 모드 τ 0.4·0.05, 소리 없는 모드 τ 0.7·0.03), 소리 모드 정지 공 (창 사건 잔존 확인용)
typedef SweepResult = ({
  List<SweepEvent> soundModeEvents,
  List<SweepEvent> silentModeEvents,
  List<RestBallSpot> soundModeRests,
});

/// 최고 정확도 영상 전체 구간 (원본: m5_test_score.sweep_video + m5_events.video_events)
/// 76프레임 구간(40 간격)마다 지면 보정 > 거친 탐색 + 크롭 히트맵 > 문턱 세트별 정지 공·사건 > 영상 전체 사건 합치기(±3) > 잔존 확인(가장 정확하게 20초, 직접 설정 2초 가능)
abstract final class AddressSweepStage {
  // 문턱 세트 2개 (τ_rest, τ_gone): 소리 모드, 소리 없는 모드
  static const List<(double, double)> _thresholdSets = <(double, double)>[
    (BallModelSettings.restThreshold, BallModelSettings.goneThreshold),
    (
      BallModelSettings.silentRestThreshold,
      BallModelSettings.silentGoneThreshold,
    ),
  ];

  static final int _tileWorkUnits = BallModelShots.addressWorkUnits(
    BallModelSettings.sweepTileFrames,
  );

  static Future<SweepResult> scan(
    BallModelReader reader,
    BallModelRuntime runtime, {
    required double Function(int departureFrame) soundSupportOf,
    required List<double> soundSeconds,
    required double progressStart,
    required double progressEnd,
    required double persistSeconds,
  }) async {
    final List<int> starts = RestBallPersistence.sweepTileStarts(
      reader.videoInfo.totalFrameCount,
    );
    final AddressWindowPreparer preparer = AddressWindowPreparer(reader);
    final List<List<AddressWindowEvent>> eventsBySet =
        <List<AddressWindowEvent>>[
          for (final (double, double) _ in _thresholdSets)
            <AddressWindowEvent>[],
        ];
    final List<List<RestBallSpot>> restsBySet = <List<RestBallSpot>>[
      for (final (double, double) _ in _thresholdSets) <RestBallSpot>[],
    ];
    for (final (int tile, int start) in starts.indexed) {
      BallModelShots.beginNthWork(
        reader.run,
        AutoTrackStage.findingBall,
        start: progressStart,
        end: progressEnd,
        done: tile,
        count: starts.length,
        plannedUnits: _tileWorkUnits,
      );
      // 다음 구간 지면 보정을 미리 시작 (지금 구간 읽기·추론과 겹침)
      if (tile + 1 < starts.length) {
        final List<int> nextFrames = _tileFrames(reader, starts[tile + 1]);
        if (nextFrames.isNotEmpty) {
          preparer.prefetchFrames(
            tile + 1,
            nextFrames,
            _allowedOf(nextFrames, tile + 1 == starts.length - 1),
          );
        }
      }
      final List<int> frames = _tileFrames(reader, start);
      if (frames.isEmpty) continue;
      final AddressWindowPlan? plan = await preparer.takeFrames(
        tile,
        frames,
        _allowedOf(frames, tile == starts.length - 1),
      );
      if (plan == null) continue;
      await _scanTile(
        reader,
        runtime,
        plan,
        soundSupportOf,
        soundSeconds,
        eventsBySet,
        restsBySet,
      );
    }
    final List<List<SweepEvent>> merged = _mergeEvents(
      reader,
      eventsBySet,
      restsBySet,
      persistSeconds,
    );
    return (
      soundModeEvents: merged[0],
      silentModeEvents: merged[1],
      soundModeRests: restsBySet[0],
    );
  }

  /// 문턱 세트별 영상 전체 사건 합치기(±3) > 잔존 확인(같은 세트 정지 공)
  static List<List<SweepEvent>> _mergeEvents(
    BallModelReader reader,
    List<List<AddressWindowEvent>> eventsBySet,
    List<List<RestBallSpot>> restsBySet,
    double persistSeconds,
  ) {
    return <List<SweepEvent>>[
      for (final (int set, List<AddressWindowEvent> events)
          in eventsBySet.indexed)
        <SweepEvent>[
          for (final AddressWindowEvent event
              in RestBallPersistence.mergeSweepEvents<AddressWindowEvent>(
                events,
                departureOf: (AddressWindowEvent event) =>
                    event.event.departureFrame,
                scoreOf: (AddressWindowEvent event) => event.event.score,
              ))
            (
              windowEvent: event,
              isBallRemaining: RestBallPersistence.isRestBallRemaining(
                departureFrame: event.event.departureFrame,
                x: event.event.x,
                y: event.event.y,
                rests: restsBySet[set],
                framesPerSecond: reader.videoInfo.framesPerSecond,
                persistSeconds: persistSeconds,
              ),
            ),
        ],
    ];
  }

  /// 구간 하나: 크롭 히트맵(타구음 창 밖은 변화 감지 게이트) > 문턱 세트마다 정지 공(원본 좌표·시작 프레임) + 허용 범위 사건
  static Future<void> _scanTile(
    BallModelReader reader,
    BallModelRuntime runtime,
    AddressWindowPlan plan,
    double Function(int departureFrame) soundSupportOf,
    List<double> soundSeconds,
    List<List<AddressWindowEvent>> eventsBySet,
    List<List<RestBallSpot>> restsBySet,
  ) async {
    const int scale = BallModelSettings.addressDownscale;
    final List<AddressCropHeatmaps> crops =
        await AddressModelStage.inferCropHeatmaps(
          reader,
          runtime,
          frames: plan.frames,
          transforms: plan.transforms,
          lastCoarsePosition: plan.frames.length - 2,
          isReuseAllowedAt: (int position) =>
              ModelInputChangeGate.isReuseAllowedFrame(
                plan.frames[position],
                soundSeconds,
                reader.videoInfo.framesPerSecond,
              ),
        );
    for (final AddressCropHeatmaps crop in crops) {
      for (final (int set, (double, double) thresholds)
          in _thresholdSets.indexed) {
        for (final RestTrack track in RestBallEventFinder.findRestTracks(
          crop.heatmaps,
          thresholds.$1,
          scale,
        )) {
          restsBySet[set].add((
            x: crop.originX + track.x * scale,
            y: crop.originY + track.y * scale,
            startFrame: plan.frames[track.startIndex],
          ));
        }
        for (final RestBallEvent event in RestBallEventFinder.findEvents(
          heatmaps: crop.heatmaps,
          frameNumbers: plan.frames,
          originX: crop.originX,
          originY: crop.originY,
          downscale: scale,
          restThreshold: thresholds.$1,
          goneThreshold: thresholds.$2,
          allowedFirstFrame: plan.allowed.first,
          allowedLastFrame: plan.allowed.last,
          returnFrames: BallModelSettings.returnFrames,
        )) {
          eventsBySet[set].add(
            AddressWindowEvent(
              event: event,
              soundSeconds:
                  event.departureFrame / reader.videoInfo.framesPerSecond,
              soundScore: soundSupportOf(event.departureFrame),
              frames: plan.frames,
              transforms: plan.transforms,
            ),
          );
        }
      }
    }
  }

  /// 구간 프레임 [시작, 시작 + 75] (영상 끝에서 자름)
  static List<int> _tileFrames(BallModelReader reader, int start) {
    final int last = start + BallModelSettings.sweepTileFrames - 1;
    return <int>[
      for (
        int frame = start;
        frame <= last && frame <= reader.lastFrame;
        frame++
      )
        frame,
    ];
  }

  static ({int first, int last}) _allowedOf(
    List<int> frames,
    bool isLastTile,
  ) => RestBallPersistence.sweepTileAllowed(frames, isLastTile: isLastTile);
}
