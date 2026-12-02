import 'dart:io';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ffmpeg_swing_source.dart';

// 실제 영상 폴더(labels.csv 포함)를 가리키는 환경 변수. 없으면 건너뜀
// labels.csv 형식: file,impact_frames (프레임 번호를 공백으로 구분, 타구 없으면 비움)
const String _videoDirectoryVariable = 'AUTO_TRACK_REAL_VIDEO_DIRECTORY';
// 1이면 폰처럼 프레임을 JPEG로 한 번 거침 / 프레임 번호 오프셋 / 파일명 부분 일치 필터
const String _jpegVariable = 'AUTO_TRACK_JPEG';
const String _offsetVariable = 'AUTO_TRACK_FRAME_OFFSET';
const String _filterVariable = 'AUTO_TRACK_FILE_FILTER';

void main() {
  final String? videoDirectory = Platform.environment[_videoDirectoryVariable];

  test(
    '실제 영상 감지 결과를 정답과 나란히 출력',
    () async {
      final List<String> labelLines = File('$videoDirectory/labels.csv')
          .readAsLinesSync()
          .skip(1)
          .where((String line) => line.isNotEmpty)
          .toList();
      for (final String labelLine in labelLines) {
        final List<String> fields = labelLine.split(',');
        if (!fields[0].contains(Platform.environment[_filterVariable] ?? '')) {
          continue;
        }
        final List<int> truthFrames = <int>[
          for (final String frame in fields[1].trim().split(' '))
            if (frame.isNotEmpty) int.parse(frame),
        ];
        final FfmpegSwingSource source = await FfmpegSwingSource.open(
          '$videoDirectory/${fields[0]}',
          isJpegRoundTrip: Platform.environment[_jpegVariable] == '1',
          frameOffset: int.parse(Platform.environment[_offsetVariable] ?? '0'),
        );
        final Stopwatch watch = Stopwatch()..start();
        final AutoTrackResult result = await const AutoTrackService().analyze(
          frameSource: source,
          audioSource: source,
          run: AutoTrackRun(),
        );
        // ignore: avoid_print
        print(
          '${fields[0]} fps=${result.framesPerSecond.toStringAsFixed(3)} truth=$truthFrames'
          ' wallMs=${watch.elapsedMilliseconds}'
          ' decodeMs=${source.decodeMilliseconds} readFrames=${source.readFrameCount}'
          ' stageMs=${result.stageMilliseconds}',
        );
        final List<int> foundFrames = <int>[];
        for (final (String tier, List<AutoTrackCandidate> shots)
            in <(String, List<AutoTrackCandidate>)>[
              ('confirmed', result.confirmedShots),
              ('possible', result.possibleShots),
            ]) {
          for (final AutoTrackCandidate candidate in shots) {
            final double frame =
                candidate.impactTime.inMicroseconds *
                result.framesPerSecond /
                1e6;
            if (tier == 'confirmed') foundFrames.add(frame.round());
            // ignore: avoid_print
            print(
              '  $tier frame=${frame.toStringAsFixed(1)} time=${(candidate.impactTime.inMilliseconds / 1000).toStringAsFixed(2)}'
              ' confidence=${candidate.confidence.toStringAsFixed(2)} kind=${candidate.kind.name}'
              ' launchPoints=${candidate.launchPoints.length} points=${candidate.points.length}'
              ' draft=${candidate.hasTrajectoryDraft} click=${candidate.clickScore.toStringAsFixed(2)}'
              ' speed=${candidate.launchSpeedMetersPerSecond?.toStringAsFixed(1)}m/s'
              ' screen=${candidate.screenSpeedDiametersPerSecond.round()}d/s slow=${candidate.isSlowMotionSuspected}'
              ' elevation=${candidate.launchElevationDegrees?.toStringAsFixed(1)} spin=${candidate.backspinRpm?.round()} club=${candidate.clubCategoryName}',
            );
            if (candidate.hasTrajectoryDraft) {
              // 화면에 그려질 곡선(초안 점을 잇는 보간 곡선)과 실제로 잡힌 공 위치의 거리
              final TrajectoryCurve curve = TrajectoryCurve.fromPoints(
                candidate.points,
              );
              final List<double> gaps = <double>[
                for (final TrajectoryPoint launchPoint
                    in candidate.launchPoints)
                  if (curve.positionAt(launchPoint.time) != null)
                    (curve.positionAt(launchPoint.time)! - launchPoint.position)
                        .distance,
              ];
              // ignore: avoid_print
              print(
                '    curve vs tracked ball (normalized): n=${gaps.length}'
                ' mean=${(gaps.reduce((double sum, double gap) => sum + gap) / gaps.length).toStringAsFixed(4)}'
                ' max=${gaps.reduce((double first, double second) => first > second ? first : second).toStringAsFixed(4)}'
                ' each=${gaps.map((double gap) => gap.toStringAsFixed(3)).join(',')}',
              );
            }
            if (candidate.kind.name == 'ballLaunch') {
              // ignore: avoid_print
              print(
                '    launch ${candidate.launchPoints.map((TrajectoryPoint point) => '${(point.time.inMicroseconds * result.framesPerSecond / 1e6).toStringAsFixed(1)}:(${point.position.dx.toStringAsFixed(3)},${point.position.dy.toStringAsFixed(3)})').join(' ')}\n'
                '    points ${candidate.points.map((TrajectoryPoint point) => '${(point.time.inMilliseconds / 1000).toStringAsFixed(2)}s:(${point.position.dx.toStringAsFixed(3)},${point.position.dy.toStringAsFixed(3)})').join(' ')}',
              );
            }
          }
        }
        final int matchedCount = truthFrames
            .where(
              (int truth) =>
                  foundFrames.any((int found) => (found - truth).abs() <= 1),
            )
            .length;
        final int falseCount = foundFrames
            .where(
              (int found) =>
                  !truthFrames.any((int truth) => (found - truth).abs() <= 1),
            )
            .length;
        // ignore: avoid_print
        print(
          '  SUMMARY truth=${truthFrames.length} matchedWithin1=$matchedCount falseConfirmed=$falseCount',
        );
      }
    },
    skip: videoDirectory == null ? '$_videoDirectoryVariable 미지정' : false,
    timeout: const Timeout(Duration(minutes: 30)),
  );
}
