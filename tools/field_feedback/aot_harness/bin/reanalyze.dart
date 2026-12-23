// 현장 피드백 재분석: 영상 1개 > 앱과 같은 AutoTrackService·분석 방식 > 단계별 시간·타구 결과 JSON
// 사용: reanalyze <영상> <quickest|fast|best> <출력 json>   환경: MODEL_SERVER="python ort_server.py <모델 폴더> <스레드>" (fast·best)
import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/harness/ffmpeg_swing_source.dart';
import 'package:ballpen_shot/harness/python_ball_model_runtime.dart';

Map<String, Object?> _describeShot(AutoTrackCandidate candidate) => <String, Object?>{
      'impactMs': candidate.impactTime.inMicroseconds / 1000,
      'confidence': candidate.confidence,
      'kind': candidate.kind.name,
      'pointCount': candidate.points.length,
      'launchSpeed': candidate.launchSpeedMetersPerSecond,
      'shape': candidate.shotShape?.name,
      // 결과 점: '시각ms:x,y' (검출 검증의 동일성 비교)
      'points': candidate.points
          .map(
            (p) =>
                '${p.time.inMilliseconds}:${p.position.dx.toStringAsFixed(4)},${p.position.dy.toStringAsFixed(4)}',
          )
          .join(' '),
      // 수작업 정답 비교용 (#668): 고른 관측 점, 편집기가 그리는 선
      'launch': _toText(candidate.launchPoints),
      'drawn': _toDrawnText(AutoTrackFlightMapper.toFlight(candidate)),
      'isLandingReached': candidate.extrapolatedTail?.isLandingReached,
    };

// 선 표본 간격 (1/60초)
const int _drawnStepMicroseconds = 16667;

/// 점 목록 > '시각ms:x,y …' (그 시각 화면 비율 좌표)
String _toText(Iterable<TrajectoryPoint> points) => points
    .map(
      (p) =>
          '${p.time.inMicroseconds / 1000}:${p.position.dx.toStringAsFixed(5)},${p.position.dy.toStringAsFixed(5)}',
    )
    .join(' ');

/// 편집기가 그리는 선의 머리 위치 (첫 점부터 끝 점까지, 화면 좌표)
String _toDrawnText(BallFlight flight) {
  final List<TrajectoryPoint> samples = <TrajectoryPoint>[];
  for (int at = flight.points.first.time.inMicroseconds;
      at <= flight.points.last.time.inMicroseconds;
      at += _drawnStepMicroseconds) {
    final Duration time = Duration(microseconds: at);
    final position = flight.curve.positionAt(time);
    if (position == null) continue;
    samples.add(TrajectoryPoint(time: time, position: flight.toFramePosition(position, time)));
  }
  return _toText(samples);
}

Future<void> main(List<String> arguments) async {
  final String videoPath = arguments[0];
  final AnalysisAccuracyMode mode = AnalysisAccuracyMode.values.byName(arguments[1]);
  final AnalysisMethodSettings methodSettings = AnalysisMethodSettings.fromPreset(mode);
  final String outputPath = arguments[2];

  // 모델 실행기: quickest 는 규칙 분석만 (앱과 같음)
  final PythonBallModelRuntime? runtime = methodSettings.isBallModelUsed
      ? await PythonBallModelRuntime.start(Platform.environment['MODEL_SERVER']!)
      : null;
  final FfmpegSwingSource source = await FfmpegSwingSource.open(videoPath);
  final Stopwatch watch = Stopwatch()..start();
  final AutoTrackResult analysisResult = await AutoTrackService(ballModelRuntime: runtime, methodSettings: methodSettings).analyze(
    frameSource: source,
    audioSource: source,
    run: AutoTrackRun(),
    videoFileName: videoPath.split('/').last,
  );
  final Map<String, Object?> report = <String, Object?>{
    'mode': mode.name,
    'totalMs': watch.elapsedMilliseconds,
    'stageMilliseconds': analysisResult.stageMilliseconds,
    'framesPerSecond': analysisResult.framesPerSecond,
    'confirmedShots': analysisResult.confirmedShots.map(_describeShot).toList(),
    'possibleShots': analysisResult.possibleShots.map(_describeShot).toList(),
  };
  File(outputPath).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(report));
  await runtime?.close();
  exit(0);
}
