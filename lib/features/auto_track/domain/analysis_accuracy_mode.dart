/// 설정 분석 방식 3개 (preferences.json 에 이름으로 저장, 학습 모델 2개는 M5 동결 m5_config.json 의 modes)
/// quickest: 규칙 분석만, 학습 모델 안 씀 (가장 빠르게)
/// fast: 소리 후보 창만, 이탈 뒤 2초 잔존 확인 (빠르게)
/// best: 영상 전체 구간 + 소리 후보 창, 잔존 확인 20초 (가장 정확하게)
enum AnalysisAccuracyMode {
  quickest,
  fast,
  best;

  /// 학습 모델 경로를 쓰는 방식인지 (quickest 만 규칙 분석)
  bool get isBallModelUsed => this != AnalysisAccuracyMode.quickest;
}
