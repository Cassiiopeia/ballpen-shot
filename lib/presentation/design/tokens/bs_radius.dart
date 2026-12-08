/// 모서리 반경 토큰 (논리 픽셀): 작은 그림, 판 안의 판, 판, 큰 판, 시트, 알약
abstract final class BsRadius {
  // 작은 그림·필름 칸
  static const double sm = 8;
  // 판 안의 판, 입력칸, 미리보기 카드
  static const double inner = 20;
  // 판, 대화상자
  static const double card = 20;
  // 안쪽 판을 품는 판 (안쪽 판보다 둥글게)
  static const double cardLarge = 32;
  // 시트 위 모서리
  static const double sheet = 32;
  // 버튼, 칩, 토글, 아래 떠 있는 줄
  static const double pill = 999;
}
