import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상 위 스코어 표시 문구 (스코어 판·모양 미리보기)
abstract final class ShotScorecardTexts {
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
  static List<({String label, String text})> toCells(
    AppLocalizations texts,
    ShotScorecard scorecard,
  ) {
    final String? relative = toRelativeLabel(scorecard);
    return <({String label, String text})>[
      if (scorecard.hole case final int holeNumber)
        (label: texts.videoHole, text: '$holeNumber'),
      if (scorecard.par case final int parCount)
        (label: texts.videoPar, text: '$parCount'),
      if (scorecard.shotNumber case final int shot)
        (label: texts.videoShot, text: '$shot'),
      if (scorecard.strokes case final int strokeCount)
        (
          label: texts.videoScore,
          text: relative == null ? '$strokeCount' : '$strokeCount ($relative)',
        ),
    ];
  }

  /// 이름·골프장 한 줄 (둘 다 비면 빈 글자)
  static String toTitleLine(ShotScorecard scorecard) => <String>[
    scorecard.playerName,
    scorecard.courseName,
  ].where((String part) => part.isNotEmpty).join(' · ');

  /// 타수 > "5타 +1" (파가 없으면 "5타")
  static String toStrokesLine(AppLocalizations texts, ShotScorecard scorecard) {
    final int? strokeCount = scorecard.strokes;
    if (strokeCount == null) return '';
    final String? relative = toRelativeLabel(scorecard);
    final String strokesText = texts.videoStrokes(strokeCount);
    return relative == null ? strokesText : '$strokesText $relative';
  }

  /// 숫자 칸 한 줄 (7홀 · 파4 · 2번째 샷 · 5타 +1)
  static String toSummaryLine(
    AppLocalizations texts,
    ShotScorecard scorecard,
  ) => <String>[
    if (scorecard.hole case final int holeNumber)
      texts.videoHoleNumber(holeNumber),
    if (scorecard.par case final int parCount) texts.videoParValue(parCount),
    if (scorecard.shotNumber case final int shot) texts.videoShotNumber(shot),
    toStrokesLine(texts, scorecard),
  ].where((String part) => part.isNotEmpty).join(' · ');
}
