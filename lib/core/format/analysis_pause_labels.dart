/// 메모리 대기로 멈춘 분석 문구: 화면(분석 카드·시트·편집)과 앱 밖 알림이 같이 씀
abstract final class AnalysisPauseLabels {
  // 제목·상태 앞 글 (뒤에 순번이나 진행률이 붙음)
  static const String title = '잠시 멈춤';
  // 10분이 지나면 멈출 수 있어 시점을 약속하지 않음
  static const String resumeLine = '여유가 생기면 이어서 할게요';
}
