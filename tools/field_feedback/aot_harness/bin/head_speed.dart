// 선 머리 화면 속도 검사 (#133): 영상 1개 > 앱과 같은 AutoTrackService·분석 방식 > 타구마다 편집기 BallFlight > 프레임별 머리 속도·급변 판정 JSON
// 사용: head_speed <영상> <quickest|fast|best> <출력 json>   환경: MODEL_SERVER (reanalyze 와 같음)
import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';
import 'package:ballpen_shot/harness/ffmpeg_swing_source.dart';
import 'package:ballpen_shot/harness/python_ball_model_runtime.dart';
import 'package:ballpen_shot/harness/trajectory_head_speed_check.dart';

/// 후보 > 저장 모양 요약 + 머리 속도 검사
Map<String, Object?> _describeShot(
  AutoTrackCandidate candidate,
  String tier,
  SwingVideoInfo videoInfo,
) {
  final BallFlight flight = AutoTrackFlightMapper.toFlight(candidate);
  return <String, Object?>{
    'tier': tier,
    'impactMs': candidate.impactTime.inMicroseconds / 1000,
    'shape': candidate.shotShape?.name,
    'isObservedTrack': flight.isObservedTrack,
    'isPathFollowing': flight.isPathFollowing,
    'hasCameraMotion': flight.cameraMotion != null,
    'pointCount': flight.points.length,
    'observedPointCount': flight.observedPoints.length,
    'virtualSpanCount': flight.virtualSpans.length,
    'tailStartMs': flight.extrapolatedTail == null
        ? null
        : flight.extrapolatedTail!.start.inMicroseconds / 1000,
    'isLandingReached': flight.extrapolatedTail?.isLandingReached,
    'curveEndMs': flight.curve.endTime.inMicroseconds / 1000,
    // 점 (시각 ms, 정규화 x, y): 진단용
    'points': <List<double>>[
      for (final TrajectoryPoint point in flight.points)
        <double>[
          point.time.inMicroseconds / 1000,
          point.position.dx,
          point.position.dy,
        ],
    ],
    'virtualSpansMs': <List<double>>[
      for (final TrajectoryVirtualSpan span in flight.virtualSpans)
        <double>[
          span.start.inMicroseconds / 1000,
          span.end.inMicroseconds / 1000,
        ],
    ],
    'headSpeed': TrajectoryHeadSpeedCheck.measure(
      flight,
      framesPerSecond: videoInfo.framesPerSecond,
      frameWidthPixels: videoInfo.analysisWidth,
      frameHeightPixels: videoInfo.analysisHeight,
    ).toJson(),
  };
}

Future<void> main(List<String> arguments) async {
  final String videoPath = arguments[0];
  final AnalysisAccuracyMode mode = AnalysisAccuracyMode.values.byName(
    arguments[1],
  );
  final AnalysisMethodSettings methodSettings =
      AnalysisMethodSettings.fromPreset(mode);
  final String outputPath = arguments[2];

  // 모델 실행기: quickest 는 규칙 분석만 (앱과 같음)
  final PythonBallModelRuntime? runtime = methodSettings.isBallModelUsed
      ? await PythonBallModelRuntime.start(
          Platform.environment['MODEL_SERVER']!,
        )
      : null;
  final FfmpegSwingSource source = await FfmpegSwingSource.open(videoPath);
  final SwingVideoInfo videoInfo = await source.readVideoInfo();
  final Stopwatch watch = Stopwatch()..start();
  final AutoTrackResult analysisResult =
      await AutoTrackService(
        ballModelRuntime: runtime,
        methodSettings: methodSettings,
      ).analyze(
        frameSource: source,
        audioSource: source,
        run: AutoTrackRun(),
        videoFileName: videoPath.split('/').last,
      );
  final Map<String, Object?> report = <String, Object?>{
    'video': videoPath.split('/').last,
    'mode': mode.name,
    'totalMs': watch.elapsedMilliseconds,
    'framesPerSecond': videoInfo.framesPerSecond,
    'frameWidth': videoInfo.analysisWidth,
    'frameHeight': videoInfo.analysisHeight,
    'shots': <Map<String, Object?>>[
      for (final AutoTrackCandidate candidate in analysisResult.confirmedShots)
        _describeShot(candidate, 'confirmed', videoInfo),
      for (final AutoTrackCandidate candidate in analysisResult.possibleShots)
        _describeShot(candidate, 'possible', videoInfo),
    ],
  };
  File(
    outputPath,
  ).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(report));
  await runtime?.close();
  exit(0);
}
