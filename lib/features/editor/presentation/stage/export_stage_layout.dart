/// 저장 화면의 장면 배치
/// fullScreen: 영상이 화면 전체, 글·버튼은 아래에 겹침 (시안 B)
/// card: 영상 카드 아래에 글·버튼 (시안 A)
enum ExportStageLayout { fullScreen, card }

/// 지금 쓰는 배치 (이 값 하나로 A·B 전환, 화면에 보이는 설정 없음)
const ExportStageLayout exportStageLayout = ExportStageLayout.fullScreen;
