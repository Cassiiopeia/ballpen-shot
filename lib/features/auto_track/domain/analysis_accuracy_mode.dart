/// 학습 모델 경로 분석 방식 (M5 동결 m5_config.json 의 modes 두 가지)
/// best: 영상 전체 구간 + 소리 후보 창, 잔존 확인 20초 (최고 정확도)
/// fast: 소리 후보 창만, 이탈 뒤 2초 잔존 확인 (빠르게)
enum AnalysisAccuracyMode { best, fast }
