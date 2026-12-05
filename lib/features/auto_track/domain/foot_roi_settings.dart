/// 발밑 관심 영역 판정 문턱값 모음 (원본: #124 Python 시제품 roi_ball.py)
/// 길이 단위 원본 px (긴 변 1920 기준), 시간 단위 초 (타구음 기준)
abstract final class FootRoiSettings {
  // 원본 해상도로 읽는 긴 변 상한 (px): 아래 px 문턱의 기준 크기
  static const int maximumSourceLongSidePixels = 1920;

  // 판정에 쓰는 프레임률: 고fps 영상은 이 간격으로 건너 읽음 (아래 프레임 수 문턱의 기준)
  static const double sampledFramesPerSecond = 30;

  // 타구음 후보: 직전 배경 대비 에너지 배수 하한, 최대 개수, 중복으로 보는 간격
  static const double minimumSoundPeakRatio = 15;
  static const int maximumSoundCandidates = 6;
  static const double soundDedupeSeconds = 0.3;

  // 분석 창: 임팩트 전 구간, 임팩트 뒤 구간
  static const double beforeImpactStartSeconds = -1.0;
  static const double beforeImpactEndSeconds = -0.15;
  static const double afterImpactStartSeconds = 0.12;
  static const double afterImpactEndSeconds = 1.0;
  static const int minimumWindowFrames = 6;
  // 공 이탈 시각이 타구음과 맞아야 하는 범위
  static const double departureBeforeSeconds = -0.12;
  static const double departureAfterSeconds = 0.22;

  // 이탈로 보는 연속 미검출 프레임 수
  static const int departureMissingFrames = 3;
  // 후보 점수: 대비 만점, 가장 흔한 이탈-타구음 시차, 시차 감점 상한 (초)
  static const double fullScoreContrast = 150;
  static const double typicalDepartureOffsetSeconds = 0.03;
  static const double maximumOffsetPenalty = 0.2;

  // 골퍼 찾기: 저해상도 축소 배수, 프레임 차이 문턱, 움직인 횟수 하한, 닫힘 반지름, 보는 구간
  static const int motionScale = 4;
  static const int motionThreshold = 16;
  static const int minimumMotionCount = 2;
  static const int motionCloseRadius = 4;
  static const double golferStartSeconds = -0.6;
  static const double golferEndSeconds = 0.3;
  // 골퍼 찾기에 쓰는 카메라 회전 속도 상한 (저해상도 px/프레임, 원본 8px): 넘는 프레임부터 임팩트 뒤 구간 제외
  static const double maximumGolferPanPixelsPerFrame = 2.0;
  // 정렬에서 사람 영역을 빼는 상한 (화면 비율, 넘으면 빼지 않음)
  static const double maximumGolferMaskShare = 0.6;

  // 관심 영역: 골퍼 키 대비 가로 반폭, 발 위, 발 아래
  static const double regionHalfWidthRatio = 1.1;
  static const double regionAboveFeetRatio = 0.5;
  static const double regionBelowFeetRatio = 0.2;
  // 발 아래 최소 폭 (px): 작게 찍힌 골퍼도 공 둘레 판정 창(최대 지름 x 2 + 지면 탐색)이 영역 안에 들도록 (#228)
  static const double minimumRegionBelowFeetPixels =
      2.0 * maximumBallDiameter + groundSearchPixels;

  // 정지 공: 지름 범위, 배경 제거(원판 열림) 반지름, 밝기 대비, 단계별 문턱 배수
  static const int minimumBallDiameter = 9;
  static const int maximumBallDiameter = 26;
  // 먼 구도 지름 하한: 골퍼 움직임 상자 높이 x 비율 (공 42.7mm / 키 약 1.75m), 모양 판정 가능한 최소 지름
  static const double ballToGolferHeightRatio = 0.024;
  static const int smallestBallDiameter = 5;
  static const int topHatRadius = 14;
  static const double minimumTopHat = 28;
  static const List<double> topHatThresholdSteps = <double>[
    1.0,
    1.5,
    2.0,
    2.5,
    3.0,
    4.0,
  ];
  // 정지 공 모양: 채움 비율 하한, 가로세로 비 상한, 같은 후보로 보는 거리, 후보 수 상한
  static const double minimumFill = 0.45;
  static const double maximumAspect = 1.8;
  static const double duplicateDistance = 4;
  static const int maximumSpotCandidates = 600;
  // 둘레 대비 하한, 고립 판정 (둘레 8칸 모두 중심보다 어두운 최소 차, 대비 비율)
  static const double minimumReferenceContrast = 20;
  // 고정 지름 하한보다 작은 점의 둘레 대비 하한 배수
  static const double smallBallContrastFactor = 2;
  static const double minimumIsolationDrop = 12;
  static const double isolationDropRatio = 0.35;

  // 존재: 기준 대비 비율 하한, 모양 정규화 상관 하한, 정렬 오차 허용 반경
  static const double matchContrastRatio = 0.5;
  static const double minimumShapeCorrelation = 0.6;
  static const int jitterRadius = 3;
  // 사라짐: 임팩트 전 존재 비율 하한, 뒤 존재 비율 상한, 재등장 탐색 반경 (지름 배수)
  static const double minimumPreviousPresence = 0.65;
  static const double maximumLaterPresence = 0.12;
  static const double returnRadiusRatio = 1.0;

  // 사라진 자리: 둘레 지면 상관 하한과 탐색 범위, 부채꼴 수와 채택 수
  static const double minimumGroundCorrelation = 0.3;
  static const int groundSearchPixels = 6;
  static const int groundSectorCount = 8;
  static const int groundSectorsKept = 3;
  // 사라진 자리에 남은 (중심-둘레) 대비 / 사라지기 전 대비의 상한
  static const double maximumResidualContrast = 0.25;
  // 사라진 자리 중앙값에 쓰는 뒤 프레임 수 하한 (격 프레임, 자리가 화면 안에 남은 것만)
  static const int minimumVacatedPlanes = 3;
  // 비켜난 칸: 둘레 부채꼴이 뒤 밝기의 이 비율보다 어두웠다가 밝아짐. 하나라도 있으면 공이 아님 (신발·바지·나뭇잎)
  static const double clearedBrightnessRatio = 0.6;
  static const int maximumClearedSectors = 0;

  // 한 영상에서 타구 간 최소 간격 (그 안에서는 가장 큰 타구음의 후보만)
  static const double minimumSwingIntervalSeconds = 5.0;
}
