/// 비행 공 점 추적 상수 (원본: F/flight_gt/tools/draft_track.py, flightlib.py)
/// 길이 원본 px (긴 변 1920 기준), 프레임 수는 30fps 기준 (고fps 영상은 건너 읽음)
abstract final class FlightDotSettings {
  // 추적 프레임률, 임팩트 뒤 최대 추적 길이 (4초)
  static const double sampledFramesPerSecond = 30;
  static const int maximumTrackFrames = 120;
  // 지면 경계: 정지 공 아래 이 거리 밑은 후보 제외 (공이 다시 보이지 않는 영역)
  static const int groundMarginPixels = 30;

  // 점 응답: 시간 배경 = 앞뒤 이웃 프레임 중앙값
  static const List<int> backgroundFrameOffsets = <int>[-8, -5, 5, 8];
  static const int backgroundReachFrames = 8;
  // 점 크기 대역 (가우시안 sigma px): 공 1~3px 강조, 큰 물체 억제
  static const double dotSigmaSmall = 1.0;
  static const double dotSigmaLarge = 3.5;
  // 국소 잡음 추정 범위 (px), 최소 잡음 (밝기, 평탄한 하늘 과민 방지)
  static const double localNoiseSigma = 15;
  static const double localNoiseGain = 1.25;
  static const double noiseFloor = 0.3;
  // 카메라 정렬 오차 가정 (px): 배경 경계 기울기 x 오차만큼 문턱을 올림
  static const double registrationErrorPixels = 1.0;
  // 큰 움직임(골퍼·클럽) 억제: 흐림 범위(px), 밝기 차 문턱 (0..255)
  static const double movingObjectSigma = 8;
  static const double movingObjectMinimumDifference = 15;
  // 넓은 흐림(국소 잡음·큰 움직임)을 계산하는 축소 배수 (부드러운 값이라 축소해도 같음)
  static const int smoothFieldShrinkFactor = 4;

  // 후보: 최소 응답 (잡음 sigma 배수), 프레임당 최대 수, 국소 최대 반경, 점수 응답 상한
  static const double candidateMinimumResponse = 4.5;
  static const int candidatesPerFrame = 60;
  static const int nonMaximumRadius = 5;
  static const double responseCap = 14.0;
  // 정지 물체 제거: 이 간격 앞뒤 프레임 같은 기준 위치에 같은 부호 응답이 남으면 정지 (나무 끝·정렬 잔차)
  static const int staticCheckOffset = 12;
  static const int staticRadius = 2;
  static const double staticResponseRatio = 0.5;
  // 정지 물체 판정용 응답 저장 배율 (응답 x 배율 > 정수 1바이트)
  static const double storedResponseScale = 4;

  // 첫 검출: 임팩트 뒤 이 프레임 안, 공 위쪽 원뿔 (|dx| < 기울기 x 상승 + 여유)
  static const int firstDetectionMaximumFrames = 6;
  static const double firstConeSlope = 0.7;
  static const double firstConeMargin = 40;
  static const double firstMinimumRisePixels = 10;
  // 첫 검출까지 프레임당 최대 이동, 상승 속도 가산 (px/프레임 x 비율, 상한)
  static const double firstMaximumStepPixels = 260;
  static const double firstSpeedBonusRatio = 0.15;
  static const double firstSpeedBonusCap = 40.0;
  // 연결 문: 기본 반경, 속도 비례, 놓칠 때마다 확장, 연속 놓침 상한
  static const double gateBasePixels = 10;
  static const double gateSpeedRatio = 0.3;
  static const double gateGrowthPerMiss = 8;
  static const int maximumConsecutiveMisses = 10;
  // 점수: 예측 거리 벌점, 놓침 벌점, 밝은 점 <-> 어두운 점 전환 벌점 (하늘 <-> 숲 전환은 허용)
  static const double distancePenalty = 0.15;
  static const double missPenalty = 3.0;
  static const double polaritySwitchPenalty = 1.5;
  static const int beamWidth = 40;
  // 이전 속도 비중 (원근으로 겉보기 속도가 빠르게 줄어 새 관측 위주)
  static const double velocitySmoothing = 0.3;
  // 두 번째 점: 첫 속도는 임팩트 직후 빠른 구간 평균이라 예측 0.6배, 창 0.6배
  static const double secondPointSpeedFactor = 0.6;
  static const double secondPointGateRatio = 0.6;

  // 다중 시작: 시작 후보 탐색 구간(임팩트 뒤 프레임), 최대 시작 수, 시작별 빔 폭
  static const int startSearchFrames = 12;
  static const int maximumStartCandidates = 30;
  static const int startBeamWidth = 20;
  // 경로 품질: 거칠기 가중치(1이면 길이 가치 0), 상승 가산(100px당), 상승 가산 상한(px)
  static const double roughnessWeight = 1.0;
  static const double riseBonusPer100Pixels = 1.0;
  static const double riseBonusCapPixels = 800;
  // 이보다 짧은 이동은 방향 잡음이 커서 거칠기 계산 제외 (px/프레임)
  static const double minimumStepForDirectionPixels = 3.0;
  // 디봇·잔디 조각: 시작이 공 가까이 + 낮게 뜸 + 짧은 연쇄, 또는 갈색, 또는 발사 직후 급정지
  static const double debrisNearBallPixels = 220;
  static const double debrisMaximumRisePixels = 220;
  static const int debrisMaximumLength = 12;
  // 갈색 정도 (dR - dB) / (|dR|+|dG|+|dB|): 흰·어두운 공 ~0, 흙·디봇 > 0.3
  static const double debrisBrownness = 0.3;
  static const int debrisBrownVotes = 2;
  static const int debrisBrownCheckedPoints = 3;
  static const double debrisPenalty = 30.0;
  // 발사 속도 유지 비율 하한: (첫 > 둘째 검출 속도) / (임팩트 지점 > 첫 검출 속도). 공 ~0.3, 거의 정지 ~0.03
  static const double minimumLaunchSpeedKeepRatio = 0.12;
  // 색 측정: 중심 반경, 둘레 고리 안·바깥 반경 (px)
  static const int colorCenterRadius = 1;
  static const int colorRingInner = 6;
  static const int colorRingOuter = 10;
}
