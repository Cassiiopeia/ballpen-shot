import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 가져오기 문구: 분석 카드 제목, 취소·공간 부족·끊김 안내 (취소 버튼 글자는 commonCancel)
abstract final class VideoImportLabels {
  // 기기로 가져오는 중: 개수를 아직 모름
  static String toPreparing(AppLocalizations texts) =>
      texts.commonImportingVideo;
  // 공간 부족 안내 제목 (본문은 formatLowSpaceBody)
  static String toLowSpaceTitle(AppLocalizations texts) =>
      texts.homeImportLowSpaceTitle;

  /// 하나씩 넣는 중: 끝낸 수 / 전체
  static String formatImporting(
    AppLocalizations texts,
    int importedCount,
    int totalCount,
  ) => texts.homeImportProgress(importedCount, totalCount);

  /// 취소로 멈춘 뒤 잠깐: 들어온 수
  static String formatCancelled(AppLocalizations texts, int importedCount) =>
      texts.homeImportCancelled(importedCount);

  /// 공간 부족으로 멈춘 뒤: 들어온 수 + 다음 행동
  static String formatLowSpaceBody(AppLocalizations texts, int importedCount) =>
      texts.homeImportLowSpaceBody(importedCount);

  // 복사·저장 실패 안내 제목 (본문은 formatSaveFailureBody)
  static String toSaveFailureTitle(AppLocalizations texts) =>
      texts.homeImportSaveFailedTitle;

  /// 저장 실패로 멈춘 뒤: 들어온 수 + 다음 행동
  static String formatSaveFailureBody(
    AppLocalizations texts,
    int importedCount,
  ) => texts.homeImportSaveFailedBody(importedCount);

  /// 지난 실행이 중간에 끊겨 빠진 영상이 있을 때 (한 번만)
  static String formatInterrupted(AppLocalizations texts, int missingCount) =>
      texts.homeImportInterrupted(missingCount);
}
