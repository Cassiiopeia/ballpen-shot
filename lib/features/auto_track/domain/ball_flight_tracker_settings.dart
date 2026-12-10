/// 연장 예측 가설 종류
enum FlightPredictorKind {
  // 최근 점 2차 맞춤 1개 (flight2 'quad', 거리 최소 선택)
  quadratic,
  // 2차 맞춤 + 감쇠 등속 (flight2 'multi', 거리 / 허용 반경 최소 선택)
  quadraticAndDamped,
}

/// 비행 점 추적 설정: 씨앗 찾기, 연장 허용 반경·방향 원뿔, 정지 물체 차단, 예측 가설
/// 원본 flight2_track.BASE 키 중 base·m12 가 쓰는 값만 (다시 잡기·다듬기·씨앗 중복 제거·반경 증가는 둘 다 꺼짐)
class BallFlightTrackerSettings {
  const BallFlightTrackerSettings({
    required this.seedThreshold,
    required this.maximumMissFrames,
    this.extendShare = 1.0,
    this.predictor = FlightPredictorKind.quadratic,
    this.isStallByFrames = false,
    this.stallLookback = 3,
    this.stallPixels = 4.0,
    this.searchLeftOffsetPixels = -330,
    this.searchRightOffsetPixels = 170,
    this.searchTopOffsetPixels = -1100,
    this.searchBottomOffsetPixels = 40,
    this.searchFrames = 12,
    this.searchTopPeakCount = 8,
    this.seedMaximumFrameGap = 3,
    this.seedMinimumSpeed = 3.0,
    this.seedMaximumSpeed = 260.0,
    this.seedMaximumAngleDegrees = 50.0,
    this.gateMinimumRadiusPixels = 18.0,
    this.gateSpeedShare = 0.35,
    this.coneDegrees = 25.0,
    this.isGateByTravel = false,
    this.coneMinimumStepPixels = 10.0,
    this.minimumStepPerFrame = 0.5,
    this.fitPointCount = 6,
    this.dampMinimumRatio = 0.6,
    this.dampMaximumRatio = 1.15,
  });

  // 씨앗 봉우리 값 문턱 (tau)
  final double seedThreshold;
  // 연속 놓침 허용 프레임 수 (max_miss, 초과하면 그 방향 연장 끝)
  final int maximumMissFrames;
  // 연장 문턱 = seedThreshold x extendShare (extend_share)
  final double extendShare;
  final FlightPredictorKind predictor;
  // 정지 물체 차단 기준: true 면 lookback 프레임 이상 전 점, false 면 lookback 점 전 점
  final bool isStallByFrames;
  final int stallLookback;
  // 기준 점에서 이 거리(px) 안이면 정지 물체로 보고 거부
  final double stallPixels;
  // 탐색 상자: 정지 공 기준 가로 -330~+170, 세로 -1100~+40 px
  final double searchLeftOffsetPixels;
  final double searchRightOffsetPixels;
  final double searchTopOffsetPixels;
  final double searchBottomOffsetPixels;
  // 이탈 후 씨앗을 찾는 프레임 수
  final int searchFrames;
  // 탐색 상자 프레임당 씨앗 후보 봉우리 수 (값 상위)
  final int searchTopPeakCount;
  // 씨앗 두 점 사이 최대 프레임 차
  final int seedMaximumFrameGap;
  // 씨앗 이동 속력 범위 (px/프레임)
  final double seedMinimumSpeed;
  final double seedMaximumSpeed;
  // (첫 점 - 정지 공) <-> (둘째 - 첫 점) 방향 차 상한 (도)
  final double seedMaximumAngleDegrees;
  // 허용 반경 = max(최소 반경, 비율 x 예측 이동) (px)
  final double gateMinimumRadiusPixels;
  final double gateSpeedShare;
  // 감쇠 등속 예측의 허용 반경 기준: false 면 감쇠된 속도 x 프레임 차, true 면 기준 점에서 예측까지 거리 (놓친 만큼 넓어짐)
  final bool isGateByTravel;
  // 예측 방향 원뿔 ±도 (예측 이동 >= coneMinimumStepPixels 일 때만)
  final double coneDegrees;
  final double coneMinimumStepPixels;
  // 연장 점은 기준 점에서 프레임당 이 거리(px) 이상 이동
  final double minimumStepPerFrame;
  // 예측 맞춤에 쓰는 연장 방향 쪽 최근 점 수
  final int fitPointCount;
  // 감쇠 등속 가설의 프레임당 속도 비율 범위
  final double dampMinimumRatio;
  final double dampMaximumRatio;

  // M5 1차 설정: flight_track (= flight2 BASE), tau 0.15, max_miss 4 (골든 대조용)
  static const BallFlightTrackerSettings m5Default = BallFlightTrackerSettings(
    seedThreshold: 0.15,
    maximumMissFrames: 4,
  );

  // M5 동결 비행 (m5_flight_config.json fv3_m12_tile256 settings "0.15" = [τ 0.15, 놓침 8, 연장 1.0], m5_config decision.flight_tau)
  static const BallFlightTrackerSettings m5Frozen = BallFlightTrackerSettings(
    seedThreshold: 0.15,
    maximumMissFrames: 8,
    predictor: FlightPredictorKind.quadraticAndDamped,
    isStallByFrames: true,
    stallLookback: 12,
  );

  // 끊긴 연쇄 다시 잇기: m5Frozen + 허용 반경을 이동 거리 기준으로. 멀어지며 급히 느려지는 공(생크)이 몇 프레임 안 보인 뒤에도 이어지게 (#430)
  static const BallFlightTrackerSettings gapRescue = BallFlightTrackerSettings(
    seedThreshold: 0.15,
    maximumMissFrames: 8,
    predictor: FlightPredictorKind.quadraticAndDamped,
    isStallByFrames: true,
    stallLookback: 12,
    isGateByTravel: true,
    extendShare: _rescueExtendShare,
  );

  // 다시 잇기 연장 문턱 배수 (0.15 > 0.2): 가려진 구간의 흐린 가짜 점(0.16)을 물고 끊기지 않게 (아이폰 디코딩에서 확인)
  static const double _rescueExtendShare = 4 / 3;

  // m12: s12f (정지 차단 12프레임 기준) + 감쇠 등속 가설, tau 0.1, max_miss 8
  static const BallFlightTrackerSettings m12 = BallFlightTrackerSettings(
    seedThreshold: 0.1,
    maximumMissFrames: 8,
    predictor: FlightPredictorKind.quadraticAndDamped,
    isStallByFrames: true,
    stallLookback: 12,
  );
}
