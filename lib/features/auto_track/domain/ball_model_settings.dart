/// 학습 모델 경로 값 모음 (#148, 원본: F/model_b_heatmap M5 규칙 D 최고 정확도 설정)
/// 길이 단위 원본 px (1080x1920 기준), 프레임 수는 영상 원래 fps 기준
abstract final class BallModelSettings {
  // 후보 창: 타구음 후보 시각 기준 앞·뒤 (초), 첫 프레임 하한 (common.py)
  static const double windowBeforeSeconds = 1.5;
  static const double windowAfterSeconds = 1.0;
  static const int firstReadableFrame = 1;

  // 발밑 띠: 기준 좌표 화면 높이 비율 위·아래 끝, 모델 입력 축소 배수, 띠 크기 단위 (축소 뒤 8의 배수)
  static const double bandTopRatio = 0.5;
  static const double bandBottomRatio = 1.0;
  static const int addressDownscale = 2;
  static const int bandUnitPixels = 16;

  // 정지 공·이탈 문턱 (소리 모드 τ_rest, τ_gone), 재등장 확인 프레임 수 (m5_common)
  static const double restThreshold = 0.4;
  static const double goneThreshold = 0.05;
  static const int returnFrames = 20;
  // 이탈 허용 범위: 타구음 후보 기준 앞·뒤 (초) (s3.candidate_range)
  static const double departureBeforeSeconds = 0.2;
  static const double departureAfterSeconds = 0.3;

  // 자동 확정 소리 점수 하한 (규칙 D a)
  static const double soundConfirmScore = 0.5;
  // 같은 스윙으로 보는 이탈 프레임 차
  static const int sameSwingFrames = 15;

  // 잔존 확인: 이탈 뒤 보는 시간 (초), 같은 자리로 보는 거리 (원본 px)
  static const double persistSeconds = 20;
  static const double persistPixels = 30;
  // 잔존 확인 근사: 표본 간격 (초), 연속으로 정지 공이 보여야 하는 표본 수, 표본 사이 위치 변동 상한 (원본 px)
  static const double persistSampleSeconds = 1.0;
  static const int persistConsecutiveSamples = 2;
  static const double persistStillPixels = 4;
  // 잔존 확인 크롭 반 변 (모델 px, 8의 배수): 30px 반경 + 모델 문맥 여백
  static const int persistCropHalfModelPixels = 64;

  // 거친 탐색: 정지 공 후보를 찾는 프레임 간격, 후보를 한 크롭으로 묶는 거리 (모델 px)
  static const int coarseFrameStride = 5;
  static const double cropMergeModelPixels = 48;
  // 크롭 문맥 여백 (모델 px, 8의 배수): 수용 영역보다 넓어 안쪽 값이 띠 전체 추론과 같음
  static const int cropHaloModelPixels = 40;
  // 크롭 안쪽 반 변 (모델 px): 정지 공 흔들림·봉우리 판정 여유
  static const int cropCoreHalfModelPixels = 16;
  // 모델 입력 위치·크기 단위 (전체 보폭)
  static const int modelStridePixels = 8;

  // 비행 추적: 이탈 뒤 추적 끝·앞 저장 프레임 수, 기준 프레임 = 이탈 + 이 값 (m5_flight_config.json)
  static const int flightHorizonFrames = 75;
  static const int flightPreFrames = 3;
  static const int flightReferenceOffset = -2;
  // 비행 영역: 정지 공 기준 가로·세로 범위 (원본 px)
  static const double flightRegionLeft = -900;
  static const double flightRegionRight = 560;
  static const double flightRegionTop = -1600;
  static const double flightRegionBottom = 200;
  // 화면에 그릴 수 있는 최소 비행 점 수 (설계 S3)
  static const int minimumFlightPoints = 3;

  // 결과 신뢰도: 확정 기본값 + 소리 가산, 후보(사용자 선택)
  static const double confirmedConfidence = 0.7;
  static const double confirmedSoundBonus = 0.15;
  static const double possibleConfidence = 0.6;
}
