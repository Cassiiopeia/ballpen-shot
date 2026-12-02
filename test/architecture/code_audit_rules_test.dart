import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'architecture_test_support.dart';

// 단일 원본: 저장 형식 JSON 키 상수 (예: static const String _pointsKey = 'points')
final RegExp _jsonKeyConstantPattern = RegExp(
  r"static const String _?\w*Key = '([^']+)'",
);

// 공통 컴포넌트 우회: 진행 원은 BsProgressSpinner 한 곳에서만 만든다
final RegExp _rawSpinnerPattern = RegExp(r'CircularProgressIndicator\(');
const Set<String> _rawSpinnerAllowedPaths = <String>{
  'lib/presentation/design/components/bs_progress_spinner.dart',
};

// 백분율 환산은 PercentLabelFormatter 한 곳에서만
final RegExp _percentScalePattern = RegExp(
  r'percentScale\s*=\s*100|\*\s*100\)\s*\.round\(\)',
);
const Set<String> _percentScaleAllowedPaths = <String>{
  'lib/core/format/percent_label_formatter.dart',
};

// 의미 없는 이름: 지역 변수·매개변수에 result, value, data, info, item, temp 단독 사용 금지
final RegExp _meaninglessNamePattern = RegExp(
  r'\b(?:final|var|int|double|String|bool|num|Object\??|List<\w+>|\w+Value|\w+Result|\w+Info|\w+Data)\??\s+'
  r'(result|results|value|values|data|info|item|temp|tmp)\b\s*[=,);:]',
);
// 예외: 프레임워크·공개 API 시그니처가 정한 이름
// ValueListenable.value, 슬라이더식 value 속성, 로그 값 정리 인자
const Set<String> _meaninglessNameAllowedPaths = <String>{
  'lib/features/editor/application/playback_clock.dart',
  'lib/presentation/design/components/bs_scrubber.dart',
  'lib/presentation/design/components/bs_scrubber_painter.dart',
  'lib/core/logging/log_value_sanitizer.dart',
  'lib/core/logging/app_log_entry.dart',
  'lib/core/logging/app_logger.dart',
};

// boolean 이름: is/has/can/should 시작 (try는 시도 후 성공 여부를 돌려주는 동작, did는 프레임워크 콜백 매개변수)
final RegExp _booleanDeclarationPattern = RegExp(
  r'\bbool\??\s+(?:get\s+)?(_?\w+)\s*(?:\(|[,;=)]|\{|$)',
  multiLine: true,
);
final RegExp _allowedBooleanNamePattern = RegExp(
  r'^_?(is|has|can|should|try|did)[A-Z]',
);

// catch-all: 분석 큐·보관함의 광범위 catch는 사유 분류(FailureReasonClassifier)나 rethrow가 있어야 함
const List<String> _failureTrackedFolders = <String>[
  'lib/features/analysis_queue/application',
  'lib/features/library/application',
];
final RegExp _catchAllPattern = RegExp(r'(?<!on \w{1,40} )catch\s*\(');

// 긴 함수: 한 함수·build는 이 줄 수 미만 (알고리즘 두 파일은 더 엄격)
const int _maximumMethodLineCount = 80;
const int _maximumAlgorithmMethodLineCount = 50;
const Set<String> _algorithmFilePaths = <String>{
  'lib/features/auto_track/domain/rest_ball_finder.dart',
  'lib/features/auto_track/domain/coarse_analyzer.dart',
};

// 예외: 이번 정리 범위 밖의 기존 긴 함수 (줄이는 방향으로만 바꿈, 새 항목 추가 금지)
// 분석 서비스·밀집 분석·궤적 연결 알고리즘은 후속 이슈, trajectory_draft_builder `_assemble`과 sanity_checker `_findIssues`는 #48 병합분, 후속 분리 예정
const Set<String> _knownLongMethodKeys = <String>{
  'lib/features/auto_track/application/auto_track_service.dart Future<AutoTrackResult> _analyze({',
  'lib/features/auto_track/domain/launch_motion_fitter.dart static LaunchMotion? fit({',
  'lib/features/auto_track/domain/trajectory_draft_builder.dart static _DraftAssembly _assemble({',
  'lib/features/auto_track/domain/trajectory_sanity_checker.dart static List<String> _findIssues(',
  'lib/features/auto_track/domain/launch_track_linker.dart static List<LaunchTrackPoint> _extendTrack({',
  'lib/features/auto_track/domain/dense_analyzer.dart static ImpactCandidate _buildCandidate(',
};

final RegExp _memberStartPattern = RegExp(r'^  [^\s/@})]');

/// 클래스 멤버 중 블록 본문(`  }`로 끝나는)의 "경로 선언줄"과 줄 수
Map<String, int> _measureMethodLineCounts(File file) {
  final List<String> lines = readCodeWithoutComments(file).split('\n');
  final Map<String, int> lineCounts = <String, int>{};
  for (int start = 0; start < lines.length; start++) {
    if (!_memberStartPattern.hasMatch(lines[start])) continue;
    for (int end = start + 1; end < lines.length; end++) {
      if (lines[end] == '  }') {
        lineCounts['${toProjectPath(file)} ${lines[start].trim()}'] =
            end - start + 1;
        break;
      }
      if (_memberStartPattern.hasMatch(lines[end])) break;
    }
  }
  return lineCounts;
}

void main() {
  final List<File> libraryFiles = listDartFiles('lib');

  test('lib 소스 파일을 찾음', () {
    expect(libraryFiles, isNotEmpty);
  });

  test('저장 형식 JSON 키는 한 곳에서만 정의 (사본이 어긋나면 데이터를 못 읽음)', () {
    final Map<String, List<String>> definitionPathsByKey =
        <String, List<String>>{};
    for (final File file in libraryFiles) {
      for (final RegExpMatch match in _jsonKeyConstantPattern.allMatches(
        readCodeWithoutComments(file),
      )) {
        definitionPathsByKey
            .putIfAbsent(match.group(1)!, () => <String>[])
            .add(toProjectPath(file));
      }
    }
    final List<String> duplicates = <String>[
      for (final MapEntry<String, List<String>> entry
          in definitionPathsByKey.entries)
        if (entry.value.length > 1) '${entry.key}: ${entry.value.join(', ')}',
    ];
    expect(duplicates, isEmpty, reason: duplicates.join('\n'));
  });

  test('CircularProgressIndicator는 BsProgressSpinner 안에서만 만듦', () {
    final List<String> violations = <String>[
      for (final File file in libraryFiles)
        if (!_rawSpinnerAllowedPaths.contains(toProjectPath(file)) &&
            _rawSpinnerPattern.hasMatch(readCodeWithoutComments(file)))
          toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('백분율 환산(* 100)은 PercentLabelFormatter 한 곳에서만', () {
    final List<String> violations = <String>[
      for (final File file in libraryFiles)
        if (!_percentScaleAllowedPaths.contains(toProjectPath(file)) &&
            _percentScalePattern.hasMatch(readCodeWithoutComments(file)))
          toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
    expect(_percentScalePattern.hasMatch('(rate * 100).round()'), isTrue);
  });

  test('의미 없는 이름(result, value, data, info 등)이 위반 예시를 잡음', () {
    for (final String snippet in <String>[
      'final AutoTrackResult result = await run();',
      'final int value = padded[index];',
      'final PackageInfo info = await load();',
      'void finish(AutoTrackResult result) {',
    ]) {
      expect(
        _meaninglessNamePattern.hasMatch(snippet),
        isTrue,
        reason: snippet,
      );
    }
    expect(
      _meaninglessNamePattern.hasMatch(
        'final AutoTrackResult autoTrackResult = await run();',
      ),
      isFalse,
    );
  });

  test('지역 변수·매개변수 이름에 result, value, data, info 등을 단독으로 쓰지 않음', () {
    final List<String> violations = <String>[
      for (final File file in libraryFiles)
        if (!_meaninglessNameAllowedPaths.contains(toProjectPath(file)))
          for (final RegExpMatch match in _meaninglessNamePattern.allMatches(
            readCodeWithoutComments(file),
          ))
            '${toProjectPath(file)}: ${match.group(0)!.trim()}',
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('boolean 이름은 is/has/can/should(try, did 포함)로 시작', () {
    final List<String> violations = <String>[
      for (final File file in libraryFiles)
        for (final RegExpMatch match in _booleanDeclarationPattern.allMatches(
          readCodeWithoutComments(file),
        ))
          if (match.group(1) != 'operator' &&
              match.group(1) != 'Function' &&
              !_allowedBooleanNamePattern.hasMatch(match.group(1)!))
            '${toProjectPath(file)}: bool ${match.group(1)}',
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
    expect(
      _allowedBooleanNamePattern.hasMatch('shouldDrawInSeparateLayer'),
      isTrue,
    );
    expect(_allowedBooleanNamePattern.hasMatch('needsLayerFor'), isFalse);
  });

  test('분석 큐·보관함의 catch는 실패 사유를 분류하거나 다시 던짐', () {
    final List<String> violations = <String>[];
    for (final String folder in _failureTrackedFolders) {
      for (final File file in listDartFiles(folder)) {
        final String code = readCodeWithoutComments(file);
        if (!_catchAllPattern.hasMatch(code)) continue;
        if (code.contains('FailureReasonClassifier') ||
            code.contains('rethrow')) {
          continue;
        }
        violations.add(toProjectPath(file));
      }
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
    expect(_catchAllPattern.hasMatch('} catch (error) {'), isTrue);
    expect(
      _catchAllPattern.hasMatch('} on FormatException catch (error) {'),
      isFalse,
    );
  });

  test('함수와 build는 길지 않음 (알고리즘 두 파일은 더 엄격)', () {
    final List<String> violations = <String>[];
    for (final File file in libraryFiles) {
      final int maximumLineCount =
          _algorithmFilePaths.contains(toProjectPath(file))
          ? _maximumAlgorithmMethodLineCount
          : _maximumMethodLineCount;
      _measureMethodLineCounts(file).forEach((String member, int lineCount) {
        if (lineCount >= maximumLineCount &&
            !_knownLongMethodKeys.contains(member)) {
          violations.add('$member ($lineCount줄, 상한 $maximumLineCount줄 미만)');
        }
      });
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
