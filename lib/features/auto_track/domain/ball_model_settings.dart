/// 학습 모델 경로 값 모음 (#148). 판정 값의 단일 원본: F/model_b_heatmap/m5_config.json (m5_best_v2, status frozen)
/// 아래 상수 주석의 `m5_config` 경로가 그 파일 키 (레포 밖 파일이라 시험에서 읽지 않음, 바꿀 때 함께 대조)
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

  // 정지 공·이탈 문턱 소리 모드 τ_rest, τ_gone (m5_config address.s3.sound_mode_taus), 재등장 확인 프레임 수 (address.s3.return_frames)
  static const double restThreshold = 0.4;
  static const double goneThreshold = 0.05;
  static const int returnFrames = 20;
  // 정지 공·이탈 문턱 소리 없는 모드 τ_rest, τ_gone (m5_config decision.silent_taus, 최고 정확도 구간 사건만)
  static const double silentRestThreshold = 0.7;
  static const double silentGoneThreshold = 0.03;
  // 이탈 허용 범위: 타구음 후보 기준 앞·뒤 (초) (s3.candidate_range)
  static const double departureBeforeSeconds = 0.2;
  static const double departureAfterSeconds = 0.3;

  // 자동 확정 소리 점수 하한 (규칙 D a, m5_config decision.sound_threshold = fast_mode.sound_threshold)
  static const double soundConfirmScore = 0.5;
  // 같은 스윙으로 보는 이탈 프레임 차 (m5_config decision.same_swing_frames)
  static const int sameSwingFrames = 15;

  // 잔존 확인: 이탈 뒤 보는 시간 (초) 최고 정확도 (m5_config address.s3.persist_seconds) / 빠르게 (fast_mode.persist_seconds)
  static const double persistSeconds = 20;
  static const double fastPersistSeconds = 2;
  // 잔존 확인 같은 자리 거리 (원본 px, m5_config address.s3.persist_pixels)
  static const double persistPixels = 30;
  // 빠르게 잔존 확인 크롭 안쪽 반 변 (모델 px): 30px 반경 + 정지 공 흔들림 여유
  static const int persistCropCoreHalfModelPixels = 20;

  // 영상 전체 구간: 구간 길이·간격 (프레임, m5_config address.sweep.tile), 같은 사건으로 합치는 이탈 차 (sweep_eval.merge ±3)
  static const int sweepTileFrames = 76;
  static const int sweepTileStepFrames = 40;
  static const int sweepMergeFrames = 3;
  // 구간 이탈 허용 끝 = 구간 끝 - 재등장 확인 여유 (sweep_eval.tile_allowed, 마지막 구간은 끝까지)
  static const int sweepTailFrames = 20;

  // 거친 탐색: 정지 공 후보를 찾는 프레임 간격, 후보를 한 크롭으로 묶는 거리 (모델 px)
  static const int coarseFrameStride = 5;
  static const double cropMergeModelPixels = 48;
  // 크롭 문맥 여백 (모델 px, 8의 배수): 수용 영역보다 넓어 안쪽 값이 띠 전체 추론과 같음
  static const int cropHaloModelPixels = 40;
  // 크롭 안쪽 반 변 (모델 px): 정지 공 흔들림·봉우리 판정 여유
  static const int cropCoreHalfModelPixels = 16;
  // 모델 입력 위치·크기 단위 (전체 보폭)
  static const int modelStridePixels = 8;

  // 비행 추적: 이탈 뒤 추적 끝·앞 저장 프레임 수, 기준 프레임 = 이탈 + 이 값 (m5_flight_config.json, 버전 fv3_m12_tile256)
  static const int flightHorizonFrames = 75;
  // 하강 이어 추적 끝 (이탈 뒤 프레임, #233): 75프레임까지 살아 있는 연쇄만 같은 규칙으로 이어 감 (30fps 6초, 정점 뒤 착지까지)
  // 판정·후보 필터(연쇄 요약)는 원본 75프레임 안 점만 씀
  static const int flightContinuationHorizonFrames = 180;
  static const int flightPreFrames = 3;
  // 다시 잇기에서 이탈보다 앞서 씨앗을 찾기 시작하는 프레임 수 (이탈을 늦게 잡으면 첫 비행 점이 빠짐)
  static const int rescueImpactLeadFrames = 2;
  static const int flightReferenceOffset = -2;
  // 비행 영역: 정지 공 기준 가로·세로 범위 (원본 px)
  static const double flightRegionLeft = -900;
  static const double flightRegionRight = 560;
  static const double flightRegionTop = -1600;
  static const double flightRegionBottom = 200;
  // 화면에 그릴 수 있는 최소 비행 점 수 (설계 S3, 판정 우선순위 '비행 3점 이상')
  static const int minimumFlightPoints = 3;

  // 후보 노출 필터 (m5_config candidates): 비행 점 수, 첫 점보다 위로 간 거리 (원본 px), 봉우리 평균
  static const int candidateMinimumFlightPoints = 8;
  static const double candidateMinimumRisePixels = 40;
  static const double candidateMinimumMeanPeak = 0.4;
  // 약한 연쇄(점 수·봉우리 평균이 후보 필터 미달)를 선으로 그리는 위로 거리 상한 (프레임 높이 비율)
  // 낮은 땅볼은 0.1 이하, 골프채·몸·하늘 오검출은 0.15 이상 (#430)
  static const double weakFlightMaximumRiseRatio = 0.12;

  // 변화 감지 게이트 (#166): 켬 여부, 바뀐 값으로 보는 입력 차 (0..1), 같은 장면으로 보는 바뀐 값 수 상한
  // 대상 = 최고 정확도 영상 전체 구간·빠르게 잔존 확인의 거친 탐색·크롭 추론, 타구음 후보 창 [-1.5s, +1.0s] 안 프레임은 항상 추론
  // 끔: parity 20편 동일·추론 0~9% 감소, 튜닝 세트 M5 검증 전
  static const bool isChangeGateEnabled = false;
  static const double changeGateValueThreshold = 0.1;
  static const int changeGateMaximumChangedValues = 0;

  // 결과 신뢰도: 확정 기본값 + 소리 가산, 후보(사용자 선택)
  static const double confirmedConfidence = 0.7;
  static const double confirmedSoundBonus = 0.15;
  static const double possibleConfidence = 0.6;
}
