import 'impact_candidate.dart';

/// 건전성 검사 결과: 최종 점, 보정한 점 수, 발견한 이상 목록, 보정 전후 값, 강등 사유
class TrajectorySanityReport {
  const TrajectorySanityReport({
    required this.points,
    required this.correctedPointCount,
    required this.issueDescriptions,
    required this.correctionNotes,
    this.demotionReason,
  });

  /// 이상이 없을 때: 점은 그대로
  const TrajectorySanityReport.unchanged(this.points)
    : correctedPointCount = 0,
      issueDescriptions = const <String>[],
      correctionNotes = const <String>[],
      demotionReason = null;

  // 보정 뒤 최종 점 (강등이면 빈 목록)
  final List<TimedScreenPoint> points;
  // 물리 모델 점으로 바꾸거나 뺀 관측 점 수
  final int correctedPointCount;
  // 첫 검사에서 발견한 이상 (사유 문구)
  final List<String> issueDescriptions;
  // 보정 전후 값 (점별 한 줄)
  final List<String> correctionNotes;
  // 보정으로도 안 풀려 확정 대신 후보로 내리는 사유 (정상이면 null)
  final String? demotionReason;

  /// 검사 범위 뒤의 점(화면 밖 하강 구간)을 그대로 이어 붙인 보고서 (보정으로 끝난 시각보다 뒤인 점만)
  TrajectorySanityReport withTailPoints(List<TimedScreenPoint> tailPoints) {
    final double lastSeconds = points.isEmpty
        ? double.negativeInfinity
        : points.last.timeSeconds;
    return TrajectorySanityReport(
      points: <TimedScreenPoint>[
        ...points,
        for (final TimedScreenPoint tailPoint in tailPoints)
          if (tailPoint.timeSeconds > lastSeconds) tailPoint,
      ],
      correctedPointCount: correctedPointCount,
      issueDescriptions: issueDescriptions,
      correctionNotes: correctionNotes,
      demotionReason: demotionReason,
    );
  }

  // 방향 꺾임 이상 문구 표식: "horizontal direction reversed 2 times" (TrajectorySanityChecker 가 이 표식으로 문구를 만듦)
  static const String directionReversedMarker = 'direction reversed';

  /// 방향 판정 이상만 (좌우·위아래 꺾임)
  List<String> get directionIssueDescriptions => <String>[
    for (final String issue in issueDescriptions)
      if (issue.contains(directionReversedMarker)) issue,
  ];

  bool get isDemoted => demotionReason != null;
  bool get hasIssue => issueDescriptions.isNotEmpty;
}
