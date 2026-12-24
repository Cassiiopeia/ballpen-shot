/// 여러 화면이 같이 쓰는 문구: 단일 원본 (화면 고유 문구는 각 위젯에 둠)
abstract final class BsLabels {
  static const String cancel = '취소';
  static const String close = '닫기';
  static const String favorites = '즐겨찾기';
  // 갤러리에서 스윙 영상을 고르는 주 버튼 (시작 화면, 보관함, 첫 실행 소개 마지막 단계)
  static const String pickVideo = '영상 고르기';
  // 궤적을 입힌 영상 내보내기 (편집 화면 버튼·시트 제목, 보관함 선택 모드 버튼, 설정 구역 제목)
  static const String saveVideo = '영상 저장';
  // 분석 중인 영상을 멈추는 버튼
  static const String cancelAnalysis = '분석 취소';
  // 샷을 분석 대기열에 다시 넣는 버튼 (편집 화면 분석 표시, 분석 목록, 보관함 선택 모드)
  static const String reanalyze = '다시 분석';
  // 필름에서 공이 맞기 직전을 골라 그 앞뒤만 분석 (편집 타구 줄, 분석 탭, #313)
  static const String pickImpactMoment = '치는 순간 지정';
  // 같은 동작을 다시 하는 버튼 (편집 저장 실패 확인, 영상 저장 실패·취소 화면)
  static const String retry = '다시 시도';
  // 설정 행 이름과 의견 화면 제목
  static const String sendFeedback = '의견 보내기';
  // 직전 편집 취소 (편집 화면 위 줄, 삭제 알림)
  static const String undo = '되돌리기';
  // 저장한 영상 전달 방법 (저장 시트 옵션·완료 화면 버튼, 설정 권한 줄)
  static const String saveToGallery = '갤러리에 저장';
  static const String share = '공유하기';
  // 이 앱의 시스템 설정 화면으로 이동 (권한 시트, 설정 권한 묶음)
  static const String openSettings = '설정 열기';
  // 분석 중 앱을 벗어나도 되는지 (진행 알약, 홈 분석 카드)
  static const String analysisContinuesInBackground = '다른 앱을 써도 계속 분석해요';
  static const String analysisNeedsAppOpen = '앱을 켜 두면 끝까지 분석해요';
}
