/// 겹침 그림이 보이는 구간 (영상 저장 계획 입력): isMoving이면 프레임마다 다시 그림, 아니면 그림 한 장
typedef OverlayChangeSpan = ({Duration start, Duration end, bool isMoving});
