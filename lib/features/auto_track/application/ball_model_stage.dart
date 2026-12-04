import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/address_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/camera_motion_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_flight_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_persist_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/sound_analysis_stage.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_color_region_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_shot_decider.dart';
import 'package:ballpen_shot/features/auto_track/domain/foot_roi_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_features.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_window.dart';

/// 사건 하나의 모든 신호: 창 사건, 비행 화면 점, 판정 입력
typedef _ModelShot = ({
  AddressWindowEvent windowEvent,
  List<TimedScreenPoint> flightPoints,
  BallModelEvent signals,
});

/// 학습 모델 경로 (#148, M5 규칙 D): 타구음 후보 > 소리 점수(모델 A) > 창마다 정지 공 이탈(어드레스 모델 + S3)
/// > 같은 사건 합치기 > 잔존 확인 > 비행 추적(비행 모델) > 판정(R + 소리 확정, R + 비행 후보, R만 버림) > 감지 후보
/// 적용할 수 없으면 null (컬러 영역을 못 읽는 소스, 무음, 타구음 후보 없음) > 호출자가 규칙 방식으로 분석
abstract final class BallModelStage {
  // 진행률: 창 분석 끝, 이 단계 끝 (나머지는 카메라 움직임)
  static const double windowProgressEnd = 0.6;
  static const double progressEnd = CameraMotionStage.progressStart;

  static Future<List<ImpactCandidate>?> analyze({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required SoundAnalysis sound,
    required AutoTrackRun run,
    required Duration chunkTimeout,
    required BallModelRuntime runtime,
  }) async {
    final AudioSamples? audio = sound.audio;
    final List<double> soundTimes = ImpactWindow.rankSoundTimes(
      sound.impactSounds,
    );
    if (frameSource is! SwingColorRegionSource ||
        audio == null ||
        soundTimes.isEmpty) {
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'model path skipped : colorSource=${frameSource is SwingColorRegionSource}'
        ' audio=${audio != null} soundCandidates=${soundTimes.length}',
      );
      return null;
    }
    final SwingColorRegionSource colorSource =
        frameSource as SwingColorRegionSource;
    final BallModelReader reader = BallModelReader(
      frameSource: frameSource,
      colorSource: colorSource,
      videoInfo: videoInfo,
      sourceSize: await run.guard(colorSource.readSourceSize(), chunkTimeout),
      run: run,
      chunkTimeout: chunkTimeout,
    );
    final List<double> soundScores = await run.timeStage(
      'modelSound',
      () => _scoreSounds(runtime, audio, soundTimes),
    );
    final List<AddressWindowEvent> windowEvents = await run.timeStage(
      'modelAddress',
      () => _findWindowEvents(reader, runtime, soundTimes, soundScores),
    );
    final List<_ModelShot> shots = await _checkEvents(
      reader,
      runtime,
      _mergeSameEvents(windowEvents),
    );
    return _decide(shots, sound, reader);
  }

  /// 후보 시각(소리 시간축)마다 log-mel > 모델 A 점수 (신호 변환은 별도 isolate)
  static Future<List<double>> _scoreSounds(
    BallModelRuntime runtime,
    AudioSamples audio,
    List<double> soundTimes,
  ) async {
    final Float32List modelSignal = await compute(
      ImpactSoundFeatures.toModelSignal,
      audio,
    );
    return <double>[
      for (final double time in soundTimes)
        await runtime.scoreImpactSound(
          ImpactSoundFeatures.logMelAt(modelSignal, time),
        ),
    ];
  }

  /// 소리 점수 높은 창부터 어드레스 사건 (사건 없는 창은 버림)
  /// 소리 낮은 창(후보만 될 수 있음)은 소리 있는 사건과 한 스윙 간격(5초) 안이면 건너뜀 (타구 뒤 소음, 계산량)
  static Future<List<AddressWindowEvent>> _findWindowEvents(
    BallModelReader reader,
    BallModelRuntime runtime,
    List<double> soundTimes,
    List<double> soundScores,
  ) async {
    final List<int> order =
        List<int>.generate(soundTimes.length, (int index) => index)..sort(
          (int first, int second) =>
              soundScores[second].compareTo(soundScores[first]),
        );
    final List<AddressWindowEvent> events = <AddressWindowEvent>[];
    for (final (int done, int index) in order.indexed) {
      reader.run.report(
        AutoTrackStage.findingBall,
        _progressBetween(
          SoundAnalysisStage.soundProgressEnd,
          windowProgressEnd,
          done / order.length,
        ),
      );
      if (_isNearSoundEvent(
        soundTimes[index] - reader.videoInfo.videoStartSeconds,
        soundScores[index],
        events,
      )) {
        AppLogger.info(
          autoTrackAnalyzeLogTag,
          'model window : sound t=${soundTimes[index].toStringAsFixed(2)}s'
          ' score=${soundScores[index].toStringAsFixed(3)} > skipped (near sound shot)',
        );
        continue;
      }
      final AddressWindowEvent? event = await AddressModelStage.analyzeWindow(
        reader,
        runtime,
        soundSeconds: soundTimes[index] - reader.videoInfo.videoStartSeconds,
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

  /// 소리 낮은 창 + 앞서 찾은 소리 있는 사건이 한 스윙 간격 안
  static bool _isNearSoundEvent(
    double soundTime,
    double soundScore,
    List<AddressWindowEvent> events,
  ) =>
      soundScore < BallModelSettings.soundConfirmScore &&
      events.any(
        (AddressWindowEvent event) =>
            event.soundScore >= BallModelSettings.soundConfirmScore &&
            (event.soundSeconds - soundTime).abs() <
                FootRoiSettings.minimumSwingIntervalSeconds,
      );

  /// 겹친 창이 찾은 같은 사건 (이탈 15프레임 안, 위치 30px 안) > 소리 점수 높은 하나
  static List<AddressWindowEvent> _mergeSameEvents(
    List<AddressWindowEvent> events,
  ) {
    final List<AddressWindowEvent> merged = <AddressWindowEvent>[];
    for (final AddressWindowEvent event in events) {
      final bool isDuplicate = merged.any(
        (AddressWindowEvent kept) =>
            (kept.event.departureFrame - event.event.departureFrame).abs() <=
                BallModelSettings.sameSwingFrames &&
            _distance(kept, event) <= BallModelSettings.persistPixels,
      );
      if (!isDuplicate) merged.add(event);
    }
    return merged;
  }

  /// 사건마다 잔존 확인(남은 공이면 버림) > 비행 추적
  static Future<List<_ModelShot>> _checkEvents(
    BallModelReader reader,
    BallModelRuntime runtime,
    List<AddressWindowEvent> events,
  ) async {
    final List<_ModelShot> shots = <_ModelShot>[];
    for (final (int done, AddressWindowEvent windowEvent) in events.indexed) {
      reader.run.report(
        AutoTrackStage.confirmingImpact,
        _progressBetween(windowProgressEnd, progressEnd, done / events.length),
      );
      final int departure = windowEvent.event.departureFrame;
      final ({double x, double y}) departureSpot = windowEvent.restPointAt(
        departure,
      );
      final bool isRemaining = await reader.run.timeStage(
        'modelPersist',
        () => BallPersistStage.isBallRemaining(
          reader,
          runtime,
          departureFrame: departure,
          spot: departureSpot,
        ),
      );
      if (isRemaining) {
        AppLogger.info(
          autoTrackAnalyzeLogTag,
          'model event : departure frame $departure > dropped (ball remaining)',
        );
        continue;
      }
      final List<TimedScreenPoint> flightPoints = await reader.run.timeStage(
        'modelFlight',
        () => BallFlightModelStage.track(
          reader,
          runtime,
          departureFrame: departure,
          referenceRest: windowEvent.restPointAt(
            departure + BallModelSettings.flightReferenceOffset,
          ),
        ),
      );
      shots.add((
        windowEvent: windowEvent,
        flightPoints: flightPoints,
        signals: BallModelEvent(
          departureFrame: departure,
          restScore: windowEvent.event.score,
          soundScore: windowEvent.soundScore,
          flightPointCount: flightPoints.length,
        ),
      ));
    }
    return shots;
  }

  /// 규칙 D 판정 > 확정·후보만 감지 후보로 (버린 사건은 로그만)
  static List<ImpactCandidate> _decide(
    List<_ModelShot> shots,
    SoundAnalysis sound,
    BallModelReader reader,
  ) {
    final Map<BallModelEvent, BallModelVerdict> verdicts =
        BallModelShotDecider.decide(<BallModelEvent>[
          for (final _ModelShot shot in shots) shot.signals,
        ]);
    final List<ImpactCandidate> candidates = <ImpactCandidate>[];
    for (final _ModelShot shot in shots) {
      final BallModelVerdict verdict = verdicts[shot.signals]!;
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'model event : departure frame ${shot.signals.departureFrame}'
        ' sound=${shot.signals.soundScore.toStringAsFixed(3)}'
        ' rest=${shot.signals.restScore.toStringAsFixed(3)}'
        ' flightPoints=${shot.signals.flightPointCount} > ${verdict.name}',
      );
      if (verdict == BallModelVerdict.rejected) continue;
      candidates.add(_toCandidate(shot, verdict, sound, reader));
    }
    return candidates;
  }

  /// 확정: 발밑 확인 표시(신뢰도 0.7 + 소리 가산), 후보: 발사 궤적 신뢰도 0.6 (사용자가 고르면 선 표시)
  static ImpactCandidate _toCandidate(
    _ModelShot shot,
    BallModelVerdict verdict,
    SoundAnalysis sound,
    BallModelReader reader,
  ) {
    final int departure = shot.signals.departureFrame;
    final ({double x, double y}) ball = shot.windowEvent.restPointAt(departure);
    final bool isConfirmed = verdict == BallModelVerdict.confirmed;
    return ImpactCandidate(
      timeSeconds: departure / reader.videoInfo.framesPerSecond,
      confidence: isConfirmed
          ? math.min(
              1,
              BallModelSettings.confirmedConfidence +
                  BallModelSettings.confirmedSoundBonus *
                      shot.signals.soundScore,
            )
          : BallModelSettings.possibleConfidence,
      kind: shot.signals.hasFlight
          ? ImpactCandidateKind.ballLaunch
          : ImpactCandidateKind.ballMoved,
      ballX: ball.x / reader.sourceSize.width,
      ballY: ball.y / reader.sourceSize.height,
      trackPoints: shot.flightPoints,
      hasMeaningfulSoundCandidate: sound.hasMeaningfulSoundCandidate,
      clickScore: shot.signals.soundScore,
      isFootRegionVerified: isConfirmed,
    );
  }

  static double _progressBetween(double start, double end, double share) =>
      start + (end - start) * share;

  static double _distance(AddressWindowEvent first, AddressWindowEvent second) {
    final double deltaX = first.event.x - second.event.x;
    final double deltaY = first.event.y - second.event.y;
    return math.sqrt(deltaX * deltaX + deltaY * deltaY);
  }
}
