import 'dart:ui';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 상황 흉내용 분석 덮개: 분석 지연(느린 기기), 분석 실패, 결과 강제(지정 시각에 확정 타구 N개)
/// 흉내가 꺼져 있으면 실제 분석 그대로 위임
class DevSimulatingAutoTrackService implements AutoTrackService {
  const DevSimulatingAutoTrackService({
    required AutoTrackService inner,
    required DevSimulation Function() readSimulation,
  }) : _inner = inner,
       _readSimulation = readSimulation;

  // 강제 결과 타구 하나의 점 수와 지속 시간(초): 왼쪽 아래에서 오른쪽 위로 포물선
  static const int _forcedPointCount = 12;
  static const double _forcedFlightSeconds = 2;
  static const double _forcedConfidence = 0.95;
  static const double _forcedFramesPerSecond = 30;

  final AutoTrackService _inner;
  final DevSimulation Function() _readSimulation;

  @override
  BallModelRuntime? get ballModelRuntime => _inner.ballModelRuntime;

  @override
  AnalysisMethodSettings get methodSettings => _inner.methodSettings;

  @override
  MemoryBudgetController? get memoryBudgetController =>
      _inner.memoryBudgetController;

  @override
  AnalysisMethodSettings get effectiveMethodSettings =>
      _inner.effectiveMethodSettings;

  @override
  Future<AutoTrackResult> analyze({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackRun run,
    String videoFileName = 'unknown',
    Duration? pickedImpactTime,
  }) async {
    final DevSimulation simulation = _readSimulation();
    if (simulation.isSlowAnalysisSimulated) {
      await Future<void>.delayed(DevSimulation.slowAnalysisDelay);
      run.throwIfCancelled();
    }
    if (simulation.isAnalysisFailureSimulated) {
      throw const AutoTrackFailedException(
        'simulated analysis failure (dev tools)',
      );
    }
    if (simulation.forcedFlightCount > 0) {
      return buildForcedResult(
        flightCount: simulation.forcedFlightCount,
        firstImpactSeconds: simulation.forcedImpactSeconds,
      );
    }
    return _inner.analyze(
      frameSource: frameSource,
      audioSource: audioSource,
      run: run,
      videoFileName: videoFileName,
      pickedImpactTime: pickedImpactTime,
    );
  }

  /// 확정 타구 flightCount개: 첫 타구 시각 + 일정 간격으로 배치
  static AutoTrackResult buildForcedResult({
    required int flightCount,
    required int firstImpactSeconds,
  }) {
    return AutoTrackResult(
      confirmedShots: <AutoTrackCandidate>[
        for (int index = 0; index < flightCount; index++)
          _buildForcedCandidate(
            Duration(
              seconds:
                  firstImpactSeconds +
                  index * DevSimulation.forcedImpactIntervalSeconds,
            ),
          ),
      ],
      possibleShots: const <AutoTrackCandidate>[],
      framesPerSecond: _forcedFramesPerSecond,
      stageMilliseconds: const <String, int>{'forced': 0},
    );
  }

  static AutoTrackCandidate _buildForcedCandidate(Duration impactTime) {
    final List<TrajectoryPoint> points = <TrajectoryPoint>[
      for (int index = 0; index < _forcedPointCount; index++)
        _buildForcedPoint(impactTime, index / (_forcedPointCount - 1)),
    ];
    return AutoTrackCandidate(
      impactTime: impactTime,
      confidence: _forcedConfidence,
      kind: ImpactCandidateKind.ballLaunch,
      points: points,
      launchPoints: points.take(2).toList(),
      hasTrajectoryDraft: true,
      clickScore: _forcedConfidence,
      screenSpeedDiametersPerSecond: 0,
      launchSpeedMetersPerSecond: null,
      isSlowMotionSuspected: false,
    );
  }

  // progress 0..1: 가로 0.3 > 0.8, 세로는 위로 올랐다 내려오는 포물선
  static TrajectoryPoint _buildForcedPoint(
    Duration impactTime,
    double progress,
  ) {
    const double startHorizontal = 0.3;
    const double horizontalSpan = 0.5;
    const double baseVertical = 0.8;
    const double peakHeight = 0.5;
    return TrajectoryPoint(
      time:
          impactTime +
          Duration(
            milliseconds: (progress * _forcedFlightSeconds * 1000).round(),
          ),
      position: Offset(
        startHorizontal + horizontalSpan * progress,
        baseVertical - peakHeight * 4 * progress * (1 - progress),
      ),
    );
  }
}
