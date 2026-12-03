import 'dart:convert';
import 'dart:io';

import 'eval_report.dart';
import 'frame_sheet.dart';
import 'piece_confusion.dart';
import 'report_environment.dart';

/// 자동 감지 평가 진입점 (레포 루트에서 실행, 사용법 docs/e2e/auto-track-evaluation.md)
/// run: 정답 세트 전체 실행 > 결과 md 저장 > 직전 결과 비교
/// compare: 저장된 결과 두 개 비교 / sheet: 후보·정답 시각 주변 프레임 시트

const String _reportTestPath =
    'test/features/auto_track/real_video_report_test.dart';
// 남의 참고 영상: 정확도 평가 제외 (폴더 이름, 파일 접두사)
const String _referenceDirectoryName = 'reference';
const String _referenceFilePrefix = 'ref_';
const String _labelFileName = 'labels.csv';
const String _resultDirectoryName = 'results';
// 종료 코드: 1 회귀, 2 실행 실패·잘못된 인자
const int _regressionExitCode = 1;
const int _failureExitCode = 2;

Future<void> main(List<String> arguments) async {
  final List<String> positional = <String>[];
  final Map<String, String> options = <String, String>{};
  for (int index = 0; index < arguments.length; index++) {
    if (arguments[index].startsWith('--') && index + 1 < arguments.length) {
      options[arguments[index].substring(2)] = arguments[++index];
    } else {
      positional.add(arguments[index]);
    }
  }
  final Directory fixtures = Directory(
    options['fixtures'] ??
        Platform.environment[videoDirectoryVariable] ??
        '${Platform.environment['HOME']}/Desktop/Programming/project/ballpen-shot-fixtures',
  );
  switch (positional) {
    case <String>[] || <String>['run']:
      exitCode = await _runEvaluation(fixtures, options);
    case <String>['compare', final String baselinePath, final String path]:
      exitCode = _compareFiles(baselinePath, path);
    case <String>['sheet', final String videoKey]:
      exitCode = await _writeSheets(fixtures, videoKey, options['seconds']);
    default:
      stderr.writeln(
        'usage: evaluate.dart [run] [--filter name] [--baseline result.md] | '
        'compare baseline.md current.md | sheet set/file [--seconds 1.5,3.0] '
        '(common: --fixtures directory)',
      );
      exitCode = _failureExitCode;
  }
}

/// 정답 세트 실행 > 기준 결과 선택 > 결과 저장 > 회귀면 1
Future<int> _runEvaluation(
  Directory fixtures,
  Map<String, String> options,
) async {
  final String filter =
      options['filter'] ?? Platform.environment[filterVariable] ?? '';
  final List<String> setNames = _findLabelSets(fixtures);
  if (setNames.isEmpty) {
    stderr.writeln('[eval] no $_labelFileName under ${fixtures.path}');
    return _failureExitCode;
  }
  final List<VideoMetric> videos = <VideoMetric>[];
  for (final String setName in setNames) {
    final List<VideoMetric>? setVideos = await _runLabelSet(
      fixtures,
      setName,
      filter,
    );
    if (setVideos == null) return _failureExitCode;
    videos.addAll(setVideos);
  }
  if (videos.isEmpty) {
    stderr.writeln('[eval] no video matched filter "$filter"');
    return _failureExitCode;
  }
  final DateTime now = DateTime.now();
  final String branch = await _readGit(<String>['branch', '--show-current']);
  final bool hasLocalChanges = (await _readGit(<String>[
    'status',
    '--porcelain',
  ])).isNotEmpty;
  final EvaluationReport report = EvaluationReport(
    createdAt: now.toIso8601String().substring(0, 19),
    branch: branch,
    commit:
        '${await _readGit(<String>['rev-parse', '--short', 'HEAD'])}${hasLocalChanges ? '+수정' : ''}',
    conditions: _describeConditions(),
    isPartial: filter.isNotEmpty,
    videos: videos,
  );
  final Directory results = Directory('${fixtures.path}/$_resultDirectoryName');
  final EvaluationReport? baseline = options['baseline'] == null
      ? _findPreviousReport(results, report.conditions)
      : EvaluationReport.fromMarkdown(
          File(options['baseline']!).readAsStringSync(),
        );
  final String stamp = report.createdAt
      .replaceAll(RegExp('[-:]'), '')
      .replaceFirst('T', '_');
  final String safeBranch = branch.replaceAll(RegExp(r'[/\\\s]'), '_');
  final File resultFile = File('${results.path}/${stamp}_$safeBranch.md');
  results.createSync(recursive: true);
  resultFile.writeAsStringSync(
    report.toMarkdown(
      baseline: baseline,
      confusionSection: buildConfusionSection(fixtures),
    ),
  );
  stdout.writeln('[eval] saved ${resultFile.path}');
  return _printVerdict(baseline, report);
}

/// 정답 세트 이름: labels.csv 가 있는 루트('.')와 바로 아래 폴더 (참고 영상 폴더 제외)
List<String> _findLabelSets(Directory fixtures) {
  bool hasLabels(Directory directory) =>
      File('${directory.path}/$_labelFileName').existsSync();
  return <String>[
    if (hasLabels(fixtures)) '.',
    ...<String>[
      for (final Directory directory
          in fixtures.listSync().whereType<Directory>())
        if (hasLabels(directory))
          directory.uri.pathSegments.reversed.elementAt(1),
    ].where((String name) => name != _referenceDirectoryName).toList()..sort(),
  ];
}

/// 정답 세트 하나를 보고서 테스트로 실행 > 영상별 지표 (테스트 실패면 null)
Future<List<VideoMetric>?> _runLabelSet(
  Directory fixtures,
  String setName,
  String filter,
) async {
  final Directory temporary = Directory.systemTemp.createTempSync('eval_');
  final File reportFile = File('${temporary.path}/report.json');
  stdout.writeln('[eval] running label set $setName');
  final Process process = await Process.start(
    'flutter',
    <String>['test', _reportTestPath, '-r', 'expanded'],
    environment: <String, String>{
      videoDirectoryVariable: setName == '.'
          ? fixtures.path
          : '${fixtures.path}/$setName',
      reportPathVariable: reportFile.path,
      filterVariable: filter,
    },
    mode: ProcessStartMode.inheritStdio,
  );
  final int testExitCode = await process.exitCode;
  if (testExitCode != 0 || !reportFile.existsSync()) {
    stderr.writeln('[eval] report test failed : exit $testExitCode');
    temporary.deleteSync(recursive: true);
    return null;
  }
  final List<dynamic> rows =
      jsonDecode(reportFile.readAsStringSync()) as List<dynamic>;
  temporary.deleteSync(recursive: true);
  return <VideoMetric>[
    for (final dynamic row in rows.cast<Map<String, dynamic>>())
      if (!(row['key'] as String).startsWith(_referenceFilePrefix))
        VideoMetric.fromJson(<String, dynamic>{
          ...row as Map<String, dynamic>,
          'key': '$setName/${row['key']}',
        }),
  ];
}

/// 같은 조건의 가장 최근 전체 실행 결과 (파일명이 시각으로 시작해 이름순 = 시간순)
EvaluationReport? _findPreviousReport(Directory results, String conditions) {
  if (!results.existsSync()) return null;
  final List<File> files =
      results
          .listSync()
          .whereType<File>()
          .where((File file) => file.path.endsWith('.md'))
          .toList()
        ..sort((File a, File b) => b.path.compareTo(a.path));
  for (final File file in files) {
    final EvaluationReport? report = EvaluationReport.fromMarkdown(
      file.readAsStringSync(),
    );
    if (report != null &&
        !report.isPartial &&
        report.conditions == conditions) {
      return report;
    }
  }
  return null;
}

int _compareFiles(String baselinePath, String currentPath) {
  final EvaluationReport? baseline = EvaluationReport.fromMarkdown(
    File(baselinePath).readAsStringSync(),
  );
  final EvaluationReport? current = EvaluationReport.fromMarkdown(
    File(currentPath).readAsStringSync(),
  );
  if (baseline == null || current == null) {
    stderr.writeln('[eval] not an evaluation result file');
    return _failureExitCode;
  }
  return _printVerdict(baseline, current);
}

int _printVerdict(EvaluationReport? baseline, EvaluationReport current) {
  if (baseline == null) {
    stdout.writeln('[eval] no previous result to compare');
    return 0;
  }
  final List<String> regressions = findRegressions(
    baseline: baseline,
    current: current,
  );
  stdout.writeln(
    '[eval] compared with ${baseline.createdAt} ${baseline.commit} : '
    '${regressions.length} regression(s)',
  );
  for (final String regression in regressions) {
    stdout.writeln('  $regression');
  }
  return regressions.isEmpty ? 0 : _regressionExitCode;
}

/// 영상의 정답·후보 시각(또는 지정 시각)마다 프레임 시트 저장
Future<int> _writeSheets(
  Directory fixtures,
  String videoKey,
  String? secondsList,
) async {
  final Directory results = Directory('${fixtures.path}/$_resultDirectoryName');
  List<double> centers = <double>[
    if (secondsList != null) ...secondsList.split(',').map(double.parse),
  ];
  if (secondsList == null) {
    final VideoMetric? video = _findPreviousReport(
      results,
      _describeConditions(),
    )?.videos.where((VideoMetric video) => video.key == videoKey).firstOrNull;
    centers = <double>[
      ...?video?.truthSeconds,
      ...?video?.candidates.map(
        (CandidateMetric candidate) => candidate.seconds,
      ),
    ]..sort();
  }
  if (centers.isEmpty) {
    stderr.writeln(
      '[eval] no time for $videoKey : run first or pass --seconds',
    );
    return _failureExitCode;
  }
  final String baseName = videoKey.replaceAll(RegExp(r'^\./|\.\w+$'), '');
  for (final double center in centers) {
    stdout.writeln(
      await writeFrameSheet(
        videoPath: '${fixtures.path}/$videoKey',
        centerSeconds: center,
        sheetFile: File(
          '${fixtures.path}/sheets/${baseName}_${center.toStringAsFixed(2)}.jpg',
        ),
      ),
    );
  }
  return 0;
}

/// 결과를 바꾸는 실행 조건 한 줄
String _describeConditions() =>
    'audio=${Platform.environment[audioConditionsVariable] ?? 'original'} '
    'jpeg=${Platform.environment[jpegVariable] ?? '0'} '
    'offset=${Platform.environment[offsetVariable] ?? '0'}';

Future<String> _readGit(List<String> arguments) async =>
    ((await Process.run('git', arguments)).stdout as String).trim();
