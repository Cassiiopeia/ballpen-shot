import 'package:flutter_test/flutter_test.dart';

import '../../tool/eval/eval_report.dart';

/// 영상 한 개짜리 평가 결과
EvaluationReport _createReport({
  int matched = 2,
  int falseConfirmed = 0,
  int frameError = 1,
}) => EvaluationReport(
  createdAt: '2026-12-03T10:00:00',
  branch: 'main',
  commit: 'abc1234',
  conditions: 'audio=original',
  isPartial: false,
  videos: <VideoMetric>[
    VideoMetric(
      key: './swing.mp4',
      framesPerSecond: 30,
      truthSeconds: <double>[1, 2],
      confirmedCount: matched + falseConfirmed,
      matchedConfirmedCount: matched,
      falseConfirmedCount: falseConfirmed,
      possibleCount: 0,
      frameErrorByTruthFrame: <String, int>{'30': frameError},
      processingMilliseconds: 1000,
      candidates: const <CandidateMetric>[],
    ),
  ],
);

void main() {
  test('결과 md를 다시 읽어 비교하고 확정 감소·오검출 증가·프레임 오차 증가만 회귀로 판정', () {
    final EvaluationReport baseline = EvaluationReport.fromMarkdown(
      _createReport().toMarkdown(baseline: null, confusionSection: '라벨 없음'),
    )!;
    List<String> compare(EvaluationReport current) =>
        findRegressions(baseline: baseline, current: current);

    expect(compare(_createReport()), isEmpty);
    expect(compare(_createReport(matched: 3, frameError: 0)), isEmpty);
    expect(
      compare(_createReport(matched: 1, falseConfirmed: 1, frameError: 2)),
      hasLength(3),
    );
  });
}
