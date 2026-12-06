/// 카메라 움직임 추정 상수 (#132). 원본 해상도 px 기준
abstract final class CameraMotionSettings {
  // 전체 평행 이동을 재는 축소 배율
  static const int coarseFactor = 4;
  // 시작값 후보: 직전 변환에 더하는 화면 중심 확대 배율 (폰 디지털 줌 급변 대응)
  static const List<double> zoomGuesses = <double>[1, 1.08, 0.93, 1.2, 0.84];
  // 확대 시작값은 차이가 이 비율만큼 작아야 채택
  static const double zoomGuessPenalty = 1.04;
  // 층 경계 (화면 높이 비율): 위 = 먼 배경, 아래 = 지면
  static const double layerSplitRatio = 0.52;
  // 타일 한 변, 층마다 쓰는 질감 상위 타일 수
  static const int tileSide = 128;
  static const int tileCount = 24;
  // 타일 맞춤 반복, 재가중 반복
  static const int fitRounds = 3;
  static const int reweightRounds = 5;
  // 재가중 기준 잔차 (px)
  static const double robustResidualPixels = 1;
  static const int minimumFitTiles = 4;
  static const int minimumPlaneTiles = 8;
  // 원근 항 억제 세기 (정규화 좌표)
  static const double perspectivePrior = 0.5;
  // 직전 프레임 대비 배율 변화 상한 (넘으면 오정합)
  static const double maximumStepScaleChange = 0.15;
  // 화면 밖에서 들어온 화소가 이 비율을 넘는 타일은 제외
  static const double maximumOutsideRatio = 0.05;
  // 맞춤 기준 화면이 프레임 안에 남은 비율 하한 (아래면 그 프레임으로 맞춤 기준 교체, #238)
  static const double minimumReferenceOverlapRatio = 0.9;
}
