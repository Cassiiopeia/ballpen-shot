import 'dart:async';
import 'dart:ui';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 임팩트 시각(초) > 시험용 타구 후보 (점 3개짜리 궤적)
AutoTrackCandidate createTestCandidate(
  double impactSeconds, {
  bool isConfirmed = true,
}) {
  final Duration impactTime = Duration(
    microseconds: (impactSeconds * Duration.microsecondsPerSecond).round(),
  );
  final List<TrajectoryPoint> points = <TrajectoryPoint>[
    TrajectoryPoint(time: impactTime, position: const Offset(0.5, 0.8)),
    TrajectoryPoint(
      time: impactTime + const Duration(milliseconds: 300),
      position: const Offset(0.5, 0.5),
    ),
    TrajectoryPoint(
      time: impactTime + const Duration(milliseconds: 900),
      position: const Offset(0.5, 0.6),
    ),
  ];
  return AutoTrackCandidate(
    impactTime: impactTime,
    confidence: isConfirmed ? 1 : 0.6,
    kind: isConfirmed
        ? ImpactCandidateKind.ballLaunch
        : ImpactCandidateKind.ballMoved,
    points: isConfirmed ? points : points.sublist(0, 1),
    launchPoints: points,
    hasTrajectoryDraft: isConfirmed,
    clickScore: 1,
    screenSpeedDiametersPerSecond: 300,
    launchSpeedMetersPerSecond: 60,
    isSlowMotionSuspected: false,
  );
}

AutoTrackResult createTestResult({
  List<double> confirmedTimes = const <double>[],
  List<double> possibleTimes = const <double>[],
}) {
  return AutoTrackResult(
    confirmedShots: <AutoTrackCandidate>[
      for (final double time in confirmedTimes) createTestCandidate(time),
    ],
    possibleShots: <AutoTrackCandidate>[
      for (final double time in possibleTimes)
        createTestCandidate(time, isConfirmed: false),
    ],
    framesPerSecond: 30,
    stageMilliseconds: const <String, int>{},
  );
}

/// 시험이 원하는 때에 진행률을 보고하고 결과를 내는 가짜 서비스
class FakeAutoTrackService extends AutoTrackService {
  FakeAutoTrackService();

  Completer<AutoTrackResult>? _pending;
  AutoTrackRun? lastRun;
  // 마지막 분석의 고른 타격 순간 (영상 전체 분석이면 null)
  Duration? lastPickedImpactTime;

  @override
  Future<AutoTrackResult> analyze({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackRun run,
    String videoFileName = 'unknown',
    Duration? pickedImpactTime,
  }) {
    lastRun = run;
    lastPickedImpactTime = pickedImpactTime;
    _pending = Completer<AutoTrackResult>();
    return _pending!.future;
  }

  void report(AutoTrackStage stage, double progress) =>
      lastRun!.report(stage, progress);

  void complete(AutoTrackResult result) => _pending!.complete(result);

  void fail(Object error) => _pending!.completeError(error);
}

/// 항상 읽기에 실패하는 오디오 소스
class ThrowingAudioSource implements SwingAudioSource {
  @override
  Future<AudioSamples?> readAudioSamples() => throw StateError('no audio');
}
