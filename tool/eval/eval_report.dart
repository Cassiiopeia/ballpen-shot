import 'dart:convert';

/// 자동 감지 평가 결과: 영상별 지표, 결과 md 변환, 회귀 판정

// 결과 md 안에 비교용 원본 값을 담는 주석 표시
const String _dataStart = '<!-- eval-data';
const String _dataEnd = 'eval-data -->';

/// 후보 한 개: 등급(confirmed·possible), 임팩트 시각(초), 정답 일치 여부
class CandidateMetric {
  const CandidateMetric({
    required this.tier,
    required this.seconds,
    required this.isMatched,
  });

  factory CandidateMetric.fromJson(Map<String, dynamic> json) =>
      CandidateMetric(
        tier: json['tier'] as String,
        seconds: (json['seconds'] as num).toDouble(),
        isMatched: json['isMatched'] as bool,
      );

  final String tier;
  final double seconds;
  final bool isMatched;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'tier': tier,
    'seconds': seconds,
    'isMatched': isMatched,
  };
}

/// 영상 한 개(오디오 조건 하나) 지표
class VideoMetric {
  const VideoMetric({
    required this.key,
    required this.framesPerSecond,
    required this.truthSeconds,
    required this.confirmedCount,
    required this.matchedConfirmedCount,
    required this.falseConfirmedCount,
    required this.possibleCount,
    required this.frameErrorByTruthFrame,
    required this.processingMilliseconds,
    required this.candidates,
  });

  factory VideoMetric.fromJson(Map<String, dynamic> json) => VideoMetric(
    key: json['key'] as String,
    framesPerSecond: (json['framesPerSecond'] as num).toDouble(),
    truthSeconds: <double>[
      for (final dynamic seconds in json['truthSeconds'] as List<dynamic>)
        (seconds as num).toDouble(),
    ],
    confirmedCount: json['confirmedCount'] as int,
    matchedConfirmedCount: json['matchedConfirmedCount'] as int,
    falseConfirmedCount: json['falseConfirmedCount'] as int,
    possibleCount: json['possibleCount'] as int,
    frameErrorByTruthFrame:
        (json['frameErrorByTruthFrame'] as Map<String, dynamic>).map(
          (String frame, dynamic error) =>
              MapEntry<String, int>(frame, error as int),
        ),
    processingMilliseconds: json['processingMilliseconds'] as int,
    candidates: <CandidateMetric>[
      for (final dynamic candidate in json['candidates'] as List<dynamic>)
        CandidateMetric.fromJson(candidate as Map<String, dynamic>),
    ],
  );

  // 정답 세트/파일명, 원본이 아닌 오디오 조건은 뒤에 [조건]
  final String key;
  final double framesPerSecond;
  final List<double> truthSeconds;
  final int confirmedCount;
  final int matchedConfirmedCount;
  // 확정 중 정답이 아닌 수
  final int falseConfirmedCount;
  final int possibleCount;
  // 정답 임팩트 프레임 > 가장 가까운 확정과의 프레임 차(절댓값), 맞은 정답만
  final Map<String, int> frameErrorByTruthFrame;
  final int processingMilliseconds;
  final List<CandidateMetric> candidates;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'key': key,
    'framesPerSecond': framesPerSecond,
    'truthSeconds': truthSeconds,
    'confirmedCount': confirmedCount,
    'matchedConfirmedCount': matchedConfirmedCount,
    'falseConfirmedCount': falseConfirmedCount,
    'possibleCount': possibleCount,
    'frameErrorByTruthFrame': frameErrorByTruthFrame,
    'processingMilliseconds': processingMilliseconds,
    'candidates': <Map<String, dynamic>>[
      for (final CandidateMetric candidate in candidates) candidate.toJson(),
    ],
  };
}

/// 실행 한 번의 결과
class EvaluationReport {
  const EvaluationReport({
    required this.createdAt,
    required this.branch,
    required this.commit,
    required this.conditions,
    required this.isPartial,
    required this.videos,
  });

  final String createdAt;
  final String branch;
  final String commit;
  // 실행 조건(오디오, JPEG, 프레임 오프셋). 같은 조건끼리만 비교
  final String conditions;
  // 파일 필터로 일부만 돌린 실행 (기준 결과로 쓰지 않음)
  final bool isPartial;
  final List<VideoMetric> videos;

  /// 결과 md > 보고서 (비교용 값이 없으면 null)
  static EvaluationReport? fromMarkdown(String markdown) {
    final int start = markdown.indexOf(_dataStart);
    final int end = markdown.indexOf(_dataEnd, start + 1);
    if (start < 0 || end < 0) return null;
    final Map<String, dynamic> json =
        jsonDecode(markdown.substring(start + _dataStart.length, end))
            as Map<String, dynamic>;
    return EvaluationReport(
      createdAt: json['createdAt'] as String,
      branch: json['branch'] as String,
      commit: json['commit'] as String,
      conditions: json['conditions'] as String,
      isPartial: json['isPartial'] as bool,
      videos: <VideoMetric>[
        for (final dynamic video in json['videos'] as List<dynamic>)
          VideoMetric.fromJson(video as Map<String, dynamic>),
      ],
    );
  }

  /// 요약 표, 영상별 표, 회귀 목록, 혼동표, 비교용 값
  String toMarkdown({
    required EvaluationReport? baseline,
    required String confusionSection,
  }) {
    final List<String> regressions = baseline == null
        ? <String>[]
        : findRegressions(baseline: baseline, current: this);
    int sum(int Function(VideoMetric) pick) =>
        videos.fold(0, (int total, VideoMetric video) => total + pick(video));
    final List<int> errors = <int>[
      for (final VideoMetric video in videos)
        ...video.frameErrorByTruthFrame.values,
    ];
    final String comparison = baseline == null
        ? '비교 기준 없음'
        : '기준: ${baseline.createdAt} ${baseline.branch} ${baseline.commit}\n\n'
              '${regressions.isEmpty ? '회귀 없음' : regressions.map((String line) => '- 회귀: $line').join('\n')}';
    return '''
# 자동 감지 평가 $createdAt

- 브랜치: $branch ($commit)
- 조건: $conditions${isPartial ? ' (일부 영상만)' : ''}

## 합계

| 영상 | 정답 타구 | 확정 | 맞는 확정 | 오검출 | 후보 | 평균 프레임 오차 | 처리 시간(초) |
|---|---|---|---|---|---|---|---|
| ${videos.length} | ${sum((v) => v.truthSeconds.length)} | ${sum((v) => v.confirmedCount)} | ${sum((v) => v.matchedConfirmedCount)} | ${sum((v) => v.falseConfirmedCount)} | ${sum((v) => v.possibleCount)} | ${_formatMean(errors)} | ${_formatSeconds(sum((v) => v.processingMilliseconds))} |

## 직전 결과 비교

$comparison

## 영상별

| 영상 | 정답 타구 | 확정 | 맞는 확정 | 오검출 | 후보 | 프레임 오차 | 처리 시간(초) |
|---|---|---|---|---|---|---|---|
${videos.map(_toRow).join('\n')}

## 공/디봇/헤드 혼동표

$confusionSection

$_dataStart
${jsonEncode(<String, dynamic>{
      'createdAt': createdAt,
      'branch': branch,
      'commit': commit,
      'conditions': conditions,
      'isPartial': isPartial,
      'videos': <Map<String, dynamic>>[for (final VideoMetric video in videos) video.toJson()],
    })}
$_dataEnd
''';
  }
}

/// 기준 대비 나빠진 항목 (맞는 확정 감소, 오검출 증가, 임팩트 프레임 오차 증가, 영상 빠짐)
List<String> findRegressions({
  required EvaluationReport baseline,
  required EvaluationReport current,
}) {
  final Map<String, VideoMetric> currentByKey = <String, VideoMetric>{
    for (final VideoMetric video in current.videos) video.key: video,
  };
  final List<String> regressions = <String>[];
  for (final VideoMetric before in baseline.videos) {
    final VideoMetric? after = currentByKey[before.key];
    if (after == null) {
      if (!current.isPartial) regressions.add('${before.key} 영상 빠짐');
      continue;
    }
    if (after.matchedConfirmedCount < before.matchedConfirmedCount) {
      regressions.add(
        '${before.key} 맞는 확정 ${before.matchedConfirmedCount} > ${after.matchedConfirmedCount}',
      );
    }
    if (after.falseConfirmedCount > before.falseConfirmedCount) {
      regressions.add(
        '${before.key} 오검출 ${before.falseConfirmedCount} > ${after.falseConfirmedCount}',
      );
    }
    for (final MapEntry<String, int> entry
        in before.frameErrorByTruthFrame.entries) {
      final int? error = after.frameErrorByTruthFrame[entry.key];
      if (error != null && error > entry.value) {
        regressions.add(
          '${before.key} 정답 프레임 ${entry.key} 오차 ${entry.value} > $error',
        );
      }
    }
  }
  return regressions;
}

String _toRow(VideoMetric video) =>
    '| ${video.key} | ${video.truthSeconds.length} | ${video.confirmedCount} '
    '| ${video.matchedConfirmedCount} | ${video.falseConfirmedCount} '
    '| ${video.possibleCount} | ${_formatMean(video.frameErrorByTruthFrame.values)} '
    '| ${_formatSeconds(video.processingMilliseconds)} |';

String _formatMean(Iterable<int> errors) => errors.isEmpty
    ? '-'
    : (errors.reduce((int a, int b) => a + b) / errors.length).toStringAsFixed(
        1,
      );

String _formatSeconds(int milliseconds) =>
    (milliseconds / 1000).toStringAsFixed(1);
