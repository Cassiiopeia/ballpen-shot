import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ffmpeg_swing_source.dart';

// 합성 영상 폴더(videos, videos_holdout 포함)를 가리키는 환경 변수. 없으면 건너뜀
const String _videoDirectoryVariable = 'AUTO_TRACK_SYNTHETIC_VIDEO_DIRECTORY';
const String _fixturePath =
    'test/features/auto_track/fixtures/python_prototype_results.json';

void main() {
  final String? videoDirectory = Platform.environment[_videoDirectoryVariable];

  test(
    'Dart 이식이 합성 영상 72개에서 Python 프로토타입과 같은 판정을 냄',
    () async {
      final List<dynamic> expectedRows =
          jsonDecode(File(_fixturePath).readAsStringSync()) as List<dynamic>;
      int realShotCount = 0, correctFrameCount = 0, autoCount = 0;
      int falseAutoCount = 0, sameDecisionCount = 0, readFrameTotal = 0;
      final List<String> differences = <String>[];
      double worstAutoTrackError = 0;
      final List<double> apexErrors = <double>[];
      for (final dynamic row in expectedRows) {
        final Map<String, dynamic> expected = row as Map<String, dynamic>;
        final double framesPerSecond = (expected['framesPerSecond'] as int)
            .toDouble();
        final FfmpegSwingSource source = FfmpegSwingSource(
          '$videoDirectory/${expected['folder']}/${expected['file']}',
          framesPerSecond: framesPerSecond,
        );
        final AutoTrackResult result = await const AutoTrackService().analyze(
          frameSource: source,
          audioSource: source,
          run: AutoTrackRun(),
        );
        readFrameTotal += source.readFrameCount;
        final AutoTrackCandidate? best = result.bestCandidate;
        final bool isAutoLaunch =
            result.decision == ImpactDecision.auto &&
            best?.kind == ImpactCandidateKind.ballLaunch;
        final int? truthImpactFrame = expected['truthImpactFrame'] as int?;
        final int? impactFrame = best == null
            ? null
            : (best.impactTime.inMicroseconds * framesPerSecond / 1e6).round();
        String frameErrorLabel = '';
        if (truthImpactFrame != null) {
          realShotCount++;
          final int? frameError = impactFrame == null
              ? null
              : impactFrame - truthImpactFrame;
          frameErrorLabel = ' frameError=$frameError';
          if (frameError != null && frameError.abs() <= 1) correctFrameCount++;
          if (isAutoLaunch) autoCount++;
        } else if (isAutoLaunch) {
          falseAutoCount++;
        }
        final Map<String, dynamic> truth =
            jsonDecode(
                  File(
                    '$videoDirectory/${expected['folder']}/${(expected['file'] as String).replaceAll('.mp4', '.json')}',
                  ).readAsStringSync(),
                )
                as Map<String, dynamic>;
        final String truthLabel = best == null
            ? ''
            : _describeAgainstTruth(best, truth, framesPerSecond);
        if (isAutoLaunch && truthImpactFrame != null) {
          final double? trackError = _measureTrackError(
            best!,
            truth,
            framesPerSecond,
          );
          if (trackError != null && trackError > worstAutoTrackError) {
            worstAutoTrackError = trackError;
          }
          final double? apexError = _measureApexError(best, truth);
          if (apexError != null &&
              !(expected['file'] as String).contains('slow_motion')) {
            apexErrors.add(apexError);
          }
        }
        final bool isSameDecision =
            result.decision.name == expected['pythonDecision'];
        if (isSameDecision) sameDecisionCount++;
        final String line =
            '${expected['folder']}/${expected['file']} fps=${expected['framesPerSecond']}'
            ' dart=${result.decision.name}/${best?.kind.name}/$impactFrame/${best?.launchPoints.length}'
            ' python=${expected['pythonDecision']}/${expected['pythonKind']}/${expected['pythonImpactFrame']}/${expected['pythonTrackPointCount']}'
            '$frameErrorLabel$truthLabel draft=${best?.hasTrajectoryDraft} points=${best?.points.length}'
            ' click=${best?.clickScore.toStringAsFixed(2)} dps=${best?.screenSpeedDiametersPerSecond.round()} mps=${best?.launchSpeedMetersPerSecond?.toStringAsFixed(1)} slow=${best?.isSlowMotionSuspected}';
        // ignore: avoid_print
        print(line);
        if (!isSameDecision || impactFrame != expected['pythonImpactFrame']) {
          differences.add(line);
        }
      }
      // ignore: avoid_print
      print(
        'SUMMARY real=$realShotCount frameWithin1=$correctFrameCount auto=$autoCount'
        ' falseAuto=$falseAutoCount sameDecision=$sameDecisionCount/${expectedRows.length}'
        ' readFrames=$readFrameTotal worstAutoTrackErrorPixels=${worstAutoTrackError.toStringAsFixed(1)}'
        ' apexErrorMedian=${(apexErrors..sort())[apexErrors.length ~/ 2].toStringAsFixed(3)} apexErrorMax=${apexErrors.last.toStringAsFixed(3)} drafts=${apexErrors.length}\nDIFFERENCES:\n${differences.join('\n')}',
      );
      expect(correctFrameCount, realShotCount);
      expect(falseAutoCount, 0);
    },
    skip: videoDirectory == null ? '$_videoDirectoryVariable 미지정' : false,
    timeout: const Timeout(Duration(minutes: 30)),
  );
}

/// 발사 직후 점의 최대 오차 (원본 720px 폭 기준 픽셀). 정답 좌표가 없으면 null
double? _measureTrackError(
  AutoTrackCandidate candidate,
  Map<String, dynamic> truth,
  double framesPerSecond,
) {
  final List<dynamic>? truthPositions =
      truth['ball_positions'] as List<dynamic>?;
  if (truthPositions == null) return null;
  double? worstError;
  for (final launchPoint in candidate.launchPoints) {
    final int frame = (launchPoint.time.inMicroseconds * framesPerSecond / 1e6)
        .round();
    for (final dynamic position in truthPositions) {
      if (position['frame'] != frame) continue;
      final double errorX =
          (launchPoint.position.dx - (position['x'] as num)) *
          (truth['frame_width'] as num);
      final double errorY =
          (launchPoint.position.dy - (position['y'] as num)) *
          (truth['frame_height'] as num);
      final double error = math.sqrt(errorX * errorX + errorY * errorY);
      if (worstError == null || error > worstError) worstError = error;
    }
  }
  return worstError;
}

/// 궤적 초안 정점과 정답 정점의 거리 (정규화 좌표). 초안이 없으면 null
double? _measureApexError(
  AutoTrackCandidate candidate,
  Map<String, dynamic> truth,
) {
  if (!candidate.hasTrajectoryDraft || truth['apex'] == null) return null;
  final apexPoint = candidate.points.reduce(
    (first, second) => first.position.dy <= second.position.dy ? first : second,
  );
  final double errorX = apexPoint.position.dx - (truth['apex']['x'] as num);
  final double errorY = apexPoint.position.dy - (truth['apex']['y'] as num);
  return math.sqrt(errorX * errorX + errorY * errorY);
}

String _describeAgainstTruth(
  AutoTrackCandidate candidate,
  Map<String, dynamic> truth,
  double framesPerSecond,
) {
  final double? trackError = _measureTrackError(
    candidate,
    truth,
    framesPerSecond,
  );
  final double? apexError = _measureApexError(candidate, truth);
  return ' trackErrorMax=${trackError?.toStringAsFixed(1)} apexError=${apexError?.toStringAsFixed(3)}';
}
