# 궤적 변경과 검증 순서

1. Galaxy 프로필 빌드에서 보관함 대기와 분석 장면, AnalysisMethodPicker를 함께 기록한다.
2. TrajectoryStylePreviewCanvas의 장면과 TrajectoryPainter의 곡선을 공유한다. 실제 진행량과 대기 애니메이션을 분리한다.
3. TrajectoryDefaultStylePage에서 기존 기본 스타일 저장 경로를 연결한다. 분석 탭에서만 작은 세그먼트를 사용한다.
4. 프레임 시간과 두 후보 녹화를 비교하고, 저장 복원, 작은 폭과 큰 글자, 동작 줄이기, 정적 분석 및 전체 테스트를 확인한다.
