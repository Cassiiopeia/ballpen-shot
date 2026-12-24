/// 가져오기 문구: 분석 카드 제목, 취소·공간 부족·끊김 안내 (취소 버튼 글자는 BsLabels.cancel)
abstract final class VideoImportLabels {
  // 기기로 가져오는 중: 개수를 아직 모름
  static const String preparing = '영상 가져오는 중';
  // 공간 부족 안내 제목 (본문은 formatLowSpaceBody)
  static const String lowSpaceTitle = '저장 공간이 부족해요';
  static const String lowSpaceAction = '공간을 비우고 다시 골라 주세요.';

  /// 하나씩 넣는 중: 끝낸 수 / 전체
  static String formatImporting(int importedCount, int totalCount) =>
      '가져오는 중 $importedCount/$totalCount';

  /// 취소로 멈춘 뒤 잠깐: 들어온 수
  static String formatCancelled(int importedCount) => '$importedCount개 가져왔어요';

  /// 공간 부족으로 멈춘 뒤: 들어온 수 + 다음 행동
  static String formatLowSpaceBody(int importedCount) =>
      '$importedCount개만 가져왔어요. $lowSpaceAction';

  // 복사·저장 실패 안내 제목 (본문은 formatSaveFailureBody)
  static const String saveFailureTitle = '영상을 저장하지 못했어요';

  /// 저장 실패로 멈춘 뒤: 들어온 수 + 다음 행동
  static String formatSaveFailureBody(int importedCount) =>
      '$importedCount개만 가져왔어요. 다시 골라 주세요.';

  /// 지난 실행이 중간에 끊겨 빠진 영상이 있을 때 (한 번만)
  static String formatInterrupted(int missingCount) =>
      '영상 $missingCount개를 가져오지 못했어요. 다시 골라 주세요.';
}
