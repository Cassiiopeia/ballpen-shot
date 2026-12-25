import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';

/// 영상 위 스코어 표시 문구 (스코어 판·모양 미리보기)
abstract final class ShotScorecardTexts {
  static const String playerName = '이름';
  static const String hole = '홀';
  static const String par = '파';
  static const String shotNumber = '샷';
  static const String strokes = '스코어';

  /// 타수의 파 대비 (E, +1, -1), 타수나 파가 없으면 null
  static String? toRelativeLabel(ShotScorecard scorecard) {
    final int? strokeCount = scorecard.strokes;
    final int? parCount = scorecard.par;
    if (strokeCount == null || parCount == null) return null;
    final int difference = strokeCount - parCount;
    if (difference == 0) return 'E';
    return difference > 0 ? '+$difference' : '$difference';
  }

  /// 채운 숫자 칸 (이름 > 값): 홀 > 파 > 샷 > 스코어(파 대비 함께)
  static List<({String label, String text})> toCells(ShotScorecard scorecard) {
    final String? relative = toRelativeLabel(scorecard);
    return <({String label, String text})>[
      if (scorecard.hole case final int holeNumber)
        (label: hole, text: '$holeNumber'),
      if (scorecard.par case final int parCount)
        (label: par, text: '$parCount'),
      if (scorecard.shotNumber case final int shot)
        (label: shotNumber, text: '$shot'),
      if (scorecard.strokes case final int strokeCount)
        (
          label: strokes,
          text: relative == null ? '$strokeCount' : '$strokeCount ($relative)',
        ),
    ];
  }

  /// 이름·골프장 한 줄 (둘 다 비면 빈 글자)
  static String toTitleLine(ShotScorecard scorecard) => <String>[
    scorecard.playerName,
    scorecard.courseName,
  ].where((String part) => part.isNotEmpty).join(' · ');

  /// 숫자 칸 한 줄 (7홀 · 파4 · 2번째 샷 · 5타 +1)
  static String toSummaryLine(ShotScorecard scorecard) {
    final String? relative = toRelativeLabel(scorecard);
    return <String>[
      if (scorecard.hole case final int holeNumber) '$holeNumber$hole',
      if (scorecard.par case final int parCount) '$par$parCount',
      if (scorecard.shotNumber case final int shot) '$shot번째 $shotNumber',
      if (scorecard.strokes case final int strokeCount)
        relative == null ? '$strokeCount타' : '$strokeCount타 $relative',
    ].join(' · ');
  }
}
