import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/address_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/address_window_scan_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/camera_motion_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_flight_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_shot.dart';
import 'package:ballpen_shot/features/auto_track/application/best_mode_shot_collector.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_persist_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/sound_analysis_stage.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_color_region_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_event_key.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_shot_decider.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_features.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_window.dart';

/// 학습 모델 경로 (#148, M5 동결 m5_best_v2 규칙 D): 타구음 후보 > 소리 점수(모델 A)
/// 최고 정확도: 영상 전체 구간 사건(잔존 20초) + 소리 0.5 이상 창 사건 > 구간 사건 비행 추적 > 판정 > 확정 창 사건 비행 추적
/// 빠르게: 소리 0.5 이상 창 사건 > 이탈 뒤 2초 잔존 확인 > 판정 > 확정 사건 비행 추적
/// 판정: R + 소리 확정, R + 비행 필터 통과(소리 없음) 후보, 나머지 버림 > 감지 후보
/// 적용할 수 없으면 null (컬러 영역을 못 읽는 소스, 무음, 타구음 후보 없음) > 호출자가 규칙 방식으로 분석
abstract final class BallModelStage {
  // 진행률: 영상 전체 구간 끝(최고 정확도), 창 분석 끝, 판정 전 확인(구간 비행·빠르게 잔존) 끝, 이 단계 끝 (나머지는 카메라 움직임)
  static const double sweepProgressEnd = 0.45;
  static const double windowProgressEnd = 0.6;
  static const double decidedFlightProgressStart = 0.85;
  static const double progressEnd = CameraMotionStage.progressStart;

  static Future<List<ImpactCandidate>?> analyze({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required SoundAnalysis sound,
    required AutoTrackRun run,
    required Duration chunkTimeout,
    required BallModelRuntime runtime,
    required AnalysisAccuracyMode mode,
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
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'model path : mode=${mode.name} ${runtime.threadSettingLabel}',
    );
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
    final List<BallModelShot> shots = switch (mode) {
      AnalysisAccuracyMode.best => await BestModeShotCollector.collect(
        reader,
        runtime,
        soundTimes,
        soundScores,
        progressStart: SoundAnalysisStage.soundProgressEnd,
        sweepProgressEnd: sweepProgressEnd,
        windowProgressEnd: windowProgressEnd,
        progressEnd: decidedFlightProgressStart,
      ),
      AnalysisAccuracyMode.fast => await _collectFastShots(
        reader,
        runtime,
        soundTimes,
        soundScores,
      ),
    };
    return _decide(shots, sound, reader, runtime);
  }

  /// 빠르게 사건 모음 (원본 m5_test_score.decide_fast): 창 사건마다 이탈 뒤 2초 잔존 확인, 비행은 판정 뒤
  static Future<List<BallModelShot>> _collectFastShots(
    BallModelReader reader,
    BallModelRuntime runtime,
    List<double> soundTimes,
    List<double> soundScores,
  ) async {
    final List<AddressWindowEvent> windowEvents = await reader.run.timeStage(
      'modelAddress',
      () => AddressWindowScanStage.findEvents(
        reader,
        runtime,
        soundTimes,
        soundScores,
        progressStart: SoundAnalysisStage.soundProgressEnd,
        progressEnd: windowProgressEnd,
      ),
    );
    final Map<BallModelEventKey, BallModelShot> pool =
        <BallModelEventKey, BallModelShot>{};
    for (final (int done, AddressWindowEvent windowEvent)
        in windowEvents.indexed) {
      final BallModelEventKey key = BallModelEventKey.of(windowEvent.event);
      if (pool.containsKey(key)) continue;
      reader.run.report(
        AutoTrackStage.confirmingImpact,
        BallModelShots.progressBetween(
          windowProgressEnd,
          decidedFlightProgressStart,
          done / windowEvents.length,
        ),
      );
      final int departure = windowEvent.event.departureFrame;
      final bool isRemaining = await reader.run.timeStage(
        'modelPersist',
        () => BallPersistStage.isBallRemaining(
          reader,
          runtime,
          departureFrame: departure,
          spot: (x: windowEvent.event.x, y: windowEvent.event.y),
        ),
      );
      if (isRemaining) {
        BallModelShots.logDropped(windowEvent);
        continue;
      }
      pool[key] = BallModelShots.toShot(
        windowEvent,
        BallFlightModelStage.noFlight,
        isWindowEvent: true,
      );
    }
    return pool.values.toList();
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

  /// 규칙 D 판정 > 확정 창 사건 비행 추적(궤적용) > 확정·후보만 감지 후보로 (버린 사건은 로그만)
  static Future<List<ImpactCandidate>> _decide(
    List<BallModelShot> shots,
    SoundAnalysis sound,
    BallModelReader reader,
    BallModelRuntime runtime,
  ) async {
    final Map<BallModelEvent, BallModelVerdict> verdicts =
        BallModelShotDecider.decide(<BallModelEvent>[
          for (final BallModelShot shot in shots) shot.signals,
        ]);
    final int flightCount = shots
        .where(
          (BallModelShot shot) => _isFlightTrackedAfterDecision(shot, verdicts),
        )
        .length;
    int flightDone = 0;
    final List<ImpactCandidate> candidates = <ImpactCandidate>[];
    for (final BallModelShot decided in shots) {
      final BallModelVerdict verdict = verdicts[decided.signals]!;
      BallModelShot shot = decided;
      if (_isFlightTrackedAfterDecision(decided, verdicts)) {
        reader.run.report(
          AutoTrackStage.confirmingImpact,
          BallModelShots.progressBetween(
            decidedFlightProgressStart,
            progressEnd,
            flightDone++ / flightCount,
          ),
        );
        shot = BallModelShots.toShot(
          decided.windowEvent,
          await BallModelShots.trackFlight(
            reader,
            runtime,
            decided.windowEvent,
          ),
          isWindowEvent: true,
        );
      }
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'model event : departure frame ${shot.signals.departureFrame}'
        ' ${shot.isWindowEvent ? 'window' : 'sweep'}'
        ' sound=${shot.signals.soundScore.toStringAsFixed(3)}'
        ' rest=${shot.signals.restScore.toStringAsFixed(3)}'
        ' flightPoints=${shot.flight.summary.pointCount}'
        ' rise=${shot.flight.summary.risePixels}'
        ' meanPeak=${shot.flight.summary.meanPeak} > ${verdict.name}',
      );
      if (verdict == BallModelVerdict.rejected) continue;
      candidates.add(_toCandidate(shot, verdict, sound, reader));
    }
    return candidates;
  }

  /// 판정 뒤 비행 추적 대상: 확정된 창 사건 (구간 사건은 판정 전에 추적)
  static bool _isFlightTrackedAfterDecision(
    BallModelShot shot,
    Map<BallModelEvent, BallModelVerdict> verdicts,
  ) =>
      shot.isWindowEvent &&
      verdicts[shot.signals] == BallModelVerdict.confirmed;

  /// 확정: 발밑 확인 표시(신뢰도 0.7 + 소리 가산), 후보: 발사 궤적 신뢰도 0.6 (사용자가 고르면 선 표시)
  static ImpactCandidate _toCandidate(
    BallModelShot shot,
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
      trackPoints: shot.flight.screenPoints,
      hasMeaningfulSoundCandidate: sound.hasMeaningfulSoundCandidate,
      clickScore: shot.signals.soundScore,
      isFootRegionVerified: isConfirmed,
    );
  }
}
