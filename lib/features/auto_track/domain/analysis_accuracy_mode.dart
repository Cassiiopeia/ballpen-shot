/// 설정 분석 방식 프리셋 3개 (preferences.json 에 이름으로 저장, 학습 모델 2개는 M5 동결 m5_config.json 의 modes)
/// quickest: 규칙 분석만, 학습 모델 안 씀 (가장 빠르게)
/// fast: 소리 후보 창만, 이탈 뒤 2초 잔존 확인 (빠르게)
/// best: 영상 전체 구간 + 소리 후보 창, 잔존 확인 20초 (가장 정확하게)
/// 3항목 값은 AnalysisMethodSettings.fromPreset 한 곳, 이 이름 3개는 현장 피드백 서버 mode 계약과 같음
enum AnalysisAccuracyMode { quickest, fast, best }
