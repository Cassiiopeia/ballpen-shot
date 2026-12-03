import 'dart:io';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ffmpeg_swing_source.dart';

// 실제 영상 폴더(labels.csv 포함)를 가리키는 환경 변수. 없으면 건너뜀
// labels.csv 형식: file,impact_frames[,impact_seconds,...] (프레임은 공백 구분, 타구 없으면 비움)
// impact_seconds 가 있으면 그 시각을 정답으로, 없으면 프레임 번호 / fps
const String _videoDirectoryVariable = 'AUTO_TRACK_REAL_VIDEO_DIRECTORY';
// 1이면 폰처럼 프레임을 JPEG로 한 번 거침 / 프레임 번호 오프셋 / 파일명 부분 일치 필터
const String _jpegVariable = 'AUTO_TRACK_JPEG';
const String _offsetVariable = 'AUTO_TRACK_FRAME_OFFSET';
const String _filterVariable = 'AUTO_TRACK_FILE_FILTER';
// 오디오 조건 쉼표 목록: original 원본, none 트랙 없음, silent 무음 트랙, weak 약화 (기본 original)
const String _audioConditionsVariable = 'AUTO_TRACK_AUDIO_CONDITIONS';
// 정답과 같은 타구로 보는 시각 차 (초)
const double _matchToleranceSeconds = 0.25;

/// 영상 한 개 결과: 정답 대비 확정·후보 지표
class _VideoScore {
  _VideoScore(this.truthCount, this.confirmedCount, this.possibleCount);

  final int truthCount;
  final int confirmedCount;
  final int possibleCount;
  int matchedConfirmed = 0;
  int matchedAny = 0;
  int falseConfirmed = 0;
  int falsePossible = 0;
}

List<double> _readTruthSeconds(List<String> fields, double fps) {
  final List<String> secondTokens = fields.length > 2
      ? fields[2].trim().split(' ')
      : <String>[];
  if (secondTokens.any((String token) => token.isNotEmpty)) {
    return <double>[
      for (final String token in secondTokens)
        if (token.isNotEmpty) double.parse(token),
    ];
  }
  return <double>[
    for (final String frame in fields[1].trim().split(' '))
      if (frame.isNotEmpty) int.parse(frame) / fps,
  ];
}

bool _isNearAny(double seconds, List<double> others) => others.any(
  (double other) => (other - seconds).abs() <= _matchToleranceSeconds,
);

_VideoScore _score(List<double> truthSeconds, AutoTrackResult result) {
  List<double> times(List<AutoTrackCandidate> shots) => <double>[
    for (final AutoTrackCandidate shot in shots)
      shot.impactTime.inMicroseconds / 1e6,
  ];
  final List<double> confirmed = times(result.confirmedShots);
  final List<double> possible = times(result.possibleShots);
  final _VideoScore score = _VideoScore(
    truthSeconds.length,
    confirmed.length,
    possible.length,
  );
  for (final double truth in truthSeconds) {
    if (_isNearAny(truth, confirmed)) score.matchedConfirmed++;
    if (_isNearAny(truth, <double>[...confirmed, ...possible])) {
      score.matchedAny++;
    }
  }
  score.falseConfirmed = confirmed
      .where((double time) => !_isNearAny(time, truthSeconds))
      .length;
  score.falsePossible = possible
      .where((double time) => !_isNearAny(time, truthSeconds))
      .length;
  return score;
}

void _printCandidates(AutoTrackResult result, List<double> truthSeconds) {
  for (final (String tier, List<AutoTrackCandidate> shots)
      in <(String, List<AutoTrackCandidate>)>[
        ('confirmed', result.confirmedShots),
        ('possible', result.possibleShots),
      ]) {
    for (final AutoTrackCandidate candidate in shots) {
      final double seconds = candidate.impactTime.inMicroseconds / 1e6;
      // ignore: avoid_print
      print(
        '  $tier time=${seconds.toStringAsFixed(2)}'
        ' match=${_isNearAny(seconds, truthSeconds)}'
        ' confidence=${candidate.confidence.toStringAsFixed(2)}'
        ' kind=${candidate.kind.name}'
        ' shape=${candidate.shotShape?.name}'
        ' launchPoints=${candidate.launchPoints.length}'
        ' tracked=${candidate.flightTrace?.linkedFrameCount}+${candidate.flightTrace?.foundFrameCount}'
        ' missed=${candidate.flightTrace?.missedFrameCount}'
        ' trackEnd=${candidate.flightTrace?.endReason.name}'
        ' click=${candidate.clickScore.toStringAsFixed(2)}'
        ' rest=(${candidate.points.first.position.dx.toStringAsFixed(3)},${candidate.points.first.position.dy.toStringAsFixed(3)})'
        ' screen=${candidate.screenSpeedDiametersPerSecond.round()}d/s'
        ' speed=${candidate.launchSpeedMetersPerSecond?.toStringAsFixed(1)}m/s',
      );
    }
  }
}

void main() {
  final String? videoDirectory = Platform.environment[_videoDirectoryVariable];

  test(
    '실제 영상 감지 결과를 정답과 나란히 출력 (±0.25초 일치, 오디오 조건별)',
    () async {
      final List<String> labelLines = File('$videoDirectory/labels.csv')
          .readAsLinesSync()
          .skip(1)
          .where((String line) => line.isNotEmpty)
          .toList();
      final List<String> audioConditions =
          (Platform.environment[_audioConditionsVariable] ?? 'original').split(
            ',',
          );
      for (final String audioCondition in audioConditions) {
        final List<_VideoScore> scores = <_VideoScore>[];
        for (final String labelLine in labelLines) {
          final List<String> fields = labelLine.split(',');
          if (!fields[0].contains(
            Platform.environment[_filterVariable] ?? '',
          )) {
            continue;
          }
          final FfmpegSwingSource source = await FfmpegSwingSource.open(
            '$videoDirectory/${fields[0]}',
            isJpegRoundTrip: Platform.environment[_jpegVariable] == '1',
            frameOffset: int.parse(
              Platform.environment[_offsetVariable] ?? '0',
            ),
            audioCondition: audioCondition,
          );
          final List<double> truthSeconds = _readTruthSeconds(
            fields,
            source.framesPerSecond,
          );
          final AutoTrackResult result = await const AutoTrackService().analyze(
            frameSource: source,
            audioSource: source,
            run: AutoTrackRun(),
          );
          final _VideoScore score = _score(truthSeconds, result);
          scores.add(score);
          // ignore: avoid_print
          print(
            '[$audioCondition] ${fields[0]} truth=${truthSeconds.map((double t) => t.toStringAsFixed(2)).toList()}'
            ' confirmed=${score.confirmedCount}(match ${score.matchedConfirmed}, false ${score.falseConfirmed})'
            ' possible=${score.possibleCount}(false ${score.falsePossible})'
            ' matchedAny=${score.matchedAny}',
          );
          _printCandidates(result, truthSeconds);
        }
        int sum(int Function(_VideoScore) pick) =>
            scores.fold(0, (int total, _VideoScore s) => total + pick(s));
        // ignore: avoid_print
        print(
          'TOTAL [$audioCondition] truth=${sum((s) => s.truthCount)}'
          ' confirmedMatched=${sum((s) => s.matchedConfirmed)}'
          ' matchedAny=${sum((s) => s.matchedAny)}'
          ' falseConfirmed=${sum((s) => s.falseConfirmed)}'
          ' confirmed=${sum((s) => s.confirmedCount)}'
          ' falsePossible=${sum((s) => s.falsePossible)}'
          ' possible=${sum((s) => s.possibleCount)}',
        );
      }
    },
    skip: videoDirectory == null ? '$_videoDirectoryVariable 미지정' : false,
    timeout: const Timeout(Duration(minutes: 60)),
  );
}
