import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/eval/eval_report.dart';
import '../../../tool/eval/report_environment.dart';
import 'ffmpeg_swing_source.dart';
import 'python_ball_model_runtime.dart';

// labels.csv 형식: file,impact_frames[,impact_seconds,...] (프레임은 공백 구분, 타구 없으면 비움)
// impact_seconds 가 있으면 그 시각을 정답으로, 없으면 프레임 번호 / fps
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

/// 점수와 감지 결과 > 영상별 지표 (임팩트 프레임 오차는 맞는 확정이 있는 정답만)
VideoMetric _toMetric({
  required String key,
  required double framesPerSecond,
  required List<double> truthSeconds,
  required _VideoScore score,
  required AutoTrackResult result,
  required int processingMilliseconds,
}) {
  final List<CandidateMetric> candidates = <CandidateMetric>[
    for (final (String tier, List<AutoTrackCandidate> shots)
        in <(String, List<AutoTrackCandidate>)>[
          ('confirmed', result.confirmedShots),
          ('possible', result.possibleShots),
        ])
      for (final AutoTrackCandidate shot in shots)
        CandidateMetric(
          tier: tier,
          seconds: shot.impactTime.inMicroseconds / 1e6,
          isMatched: _isNearAny(
            shot.impactTime.inMicroseconds / 1e6,
            truthSeconds,
          ),
        ),
  ];
  final Map<String, int> frameErrorByTruthFrame = <String, int>{};
  for (final double truth in truthSeconds) {
    final List<int> errors = <int>[
      for (final CandidateMetric candidate in candidates)
        if (candidate.tier == 'confirmed' &&
            _isNearAny(candidate.seconds, <double>[truth]))
          ((candidate.seconds - truth) * framesPerSecond).round().abs(),
    ]..sort();
    if (errors.isNotEmpty) {
      frameErrorByTruthFrame['${(truth * framesPerSecond).round()}'] =
          errors.first;
    }
  }
  return VideoMetric(
    key: key,
    framesPerSecond: framesPerSecond,
    truthSeconds: truthSeconds,
    confirmedCount: score.confirmedCount,
    matchedConfirmedCount: score.matchedConfirmed,
    falseConfirmedCount: score.falseConfirmed,
    possibleCount: score.possibleCount,
    frameErrorByTruthFrame: frameErrorByTruthFrame,
    processingMilliseconds: processingMilliseconds,
    candidates: candidates,
  );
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
      // 발사 점 (시각초:정규화 x,y) > Python 기준값과 프레임별 위치 대조 (#148 L4)
      // ignore: avoid_print
      print(
        '    launch=${candidate.launchPoints.map((TrajectoryPoint point) => '${(point.time.inMicroseconds / 1e6).toStringAsFixed(4)}:${point.position.dx.toStringAsFixed(5)},${point.position.dy.toStringAsFixed(5)}').join(' ')}',
      );
    }
  }
}

void main() {
  final String? videoDirectory = Platform.environment[videoDirectoryVariable];

  test(
    '실제 영상 감지 결과를 정답과 나란히 출력 (±0.25초 일치, 오디오 조건별)',
    () async {
      final List<String> labelLines = File('$videoDirectory/labels.csv')
          .readAsLinesSync()
          .skip(1)
          .where((String line) => line.isNotEmpty)
          .toList();
      final List<String> audioConditions =
          (Platform.environment[audioConditionsVariable] ?? 'original').split(
            ',',
          );
      final List<VideoMetric> metrics = <VideoMetric>[];
      final String? modelServerCommand =
          Platform.environment[modelServerVariable];
      final PythonBallModelRuntime? modelRuntime = modelServerCommand == null
          ? null
          : await PythonBallModelRuntime.start(modelServerCommand);
      final AutoTrackService service = AutoTrackService(
        ballModelRuntime: modelRuntime,
      );
      for (final String audioCondition in audioConditions) {
        final List<_VideoScore> scores = <_VideoScore>[];
        for (final String labelLine in labelLines) {
          final List<String> fields = labelLine.split(',');
          if (!fields[0].contains(Platform.environment[filterVariable] ?? '')) {
            continue;
          }
          final FfmpegSwingSource source = await FfmpegSwingSource.open(
            '$videoDirectory/${fields[0]}',
            isJpegRoundTrip: Platform.environment[jpegVariable] == '1',
            frameOffset: int.parse(Platform.environment[offsetVariable] ?? '0'),
            audioCondition: audioCondition,
          );
          final List<double> truthSeconds = _readTruthSeconds(
            fields,
            source.framesPerSecond,
          );
          final Stopwatch watch = Stopwatch()..start();
          final AutoTrackResult result = await service.analyze(
            frameSource: source,
            audioSource: source,
            run: AutoTrackRun(),
          );
          watch.stop();
          final _VideoScore score = _score(truthSeconds, result);
          scores.add(score);
          metrics.add(
            _toMetric(
              key: audioCondition == 'original'
                  ? fields[0]
                  : '${fields[0]} [$audioCondition]',
              framesPerSecond: source.framesPerSecond,
              truthSeconds: truthSeconds,
              score: score,
              result: result,
              processingMilliseconds: watch.elapsedMilliseconds,
            ),
          );
          // ignore: avoid_print
          print(
            '[$audioCondition] ${fields[0]} truth=${truthSeconds.map((double t) => t.toStringAsFixed(2)).toList()}'
            ' confirmed=${score.confirmedCount}(match ${score.matchedConfirmed}, false ${score.falseConfirmed})'
            ' possible=${score.possibleCount}(false ${score.falsePossible})'
            ' matchedAny=${score.matchedAny}',
          );
          _printCandidates(result, truthSeconds);
          // ignore: avoid_print
          print('  stages=${result.stageMilliseconds}');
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
      // ignore: avoid_print
      print(
        'MODEL calls=${modelRuntime?.callCountByModel}'
        ' inferenceMs=${modelRuntime?.inferenceMillisecondsByModel}',
      );
      await modelRuntime?.close();
      final String? reportPath = Platform.environment[reportPathVariable];
      if (reportPath != null) {
        File(reportPath).writeAsStringSync(
          jsonEncode(<Map<String, dynamic>>[
            for (final VideoMetric metric in metrics) metric.toJson(),
          ]),
        );
      }
    },
    skip: videoDirectory == null ? '$videoDirectoryVariable 미지정' : false,
    timeout: const Timeout(Duration(minutes: 60)),
  );
}
