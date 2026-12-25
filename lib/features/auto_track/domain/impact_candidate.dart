import 'flight_trace.dart';
import 'launch_condition_estimator.dart';
import 'rest_object_judge.dart';
import 'shot_shape.dart';
import 'trajectory_sanity_checker.dart';

/// 후보 종류: ballLaunch 공 발사 확인, ballMoved 공이 사라지기만 함
enum ImpactCandidateKind { ballLaunch, ballMoved }

/// 판정: auto 자동 채택, review 후보 제시, manual 수동
enum ImpactDecision { auto, review, manual }

/// 화면 위 한 점: 영상 시각(초)과 정규화 위치(0..1)
typedef TimedScreenPoint = ({double timeSeconds, double x, double y});

/// 임팩트 후보: 시각, 신뢰도, 공 위치, 발사 직후 점, 궤적 초안
class ImpactCandidate {
  const ImpactCandidate({
    required this.timeSeconds,
    required this.confidence,
    required this.kind,
    this.ballX,
    this.ballY,
    this.trackPoints = const <TimedScreenPoint>[],
    this.draftPoints = const <TimedScreenPoint>[],
    this.isSlowMotionSuspected = false,
    this.hasMeaningfulSoundCandidate = false,
    this.clickScore = 0,
    this.screenSpeedDiametersPerSecond = 0,
    this.launchSpeedMetersPerSecond,
    this.launchElevationDegrees,
    this.backspinRpm,
    this.clubCategory,
    this.trajectorySanity,
    this.launchRejectionReason,
    this.flightTrace,
    this.isWeakRestBall = false,
    this.shotShape,
    this.restObject,
    this.isFootRegionVerified = false,
    this.isModelFlightDiscarded = false,
    this.isFlightTailDroppedAfterGap = false,
    this.isStrongLaunchFlight = false,
    this.isDoubtfulFallback = false,
  });

  final double timeSeconds;
  // 0..1
  final double confidence;
  final ImpactCandidateKind kind;
  // 정지해 있던 공 위치 (정규화)
  final double? ballX;
  final double? ballY;
  final List<TimedScreenPoint> trackPoints;
  // 비어 있으면 초안 없음 (궤적 4점 미만 또는 슬로모션 판별 불확실), 추적 점에 다시 맞췄으면 그 결과
  final List<TimedScreenPoint> draftPoints;
  final bool isSlowMotionSuspected;
  // 영상에 의미 있는 타구음 후보가 있었는지 (기록용, 판정 조건 아님)
  final bool hasMeaningfulSoundCandidate;
  final double clickScore;
  final double screenSpeedDiametersPerSecond;
  final double? launchSpeedMetersPerSecond;
  // 궤적 초안에 쓴 발사 조건 (초안이 없으면 null)
  final double? launchElevationDegrees;
  final double? backspinRpm;
  final ClubCategory? clubCategory;
  // 궤적 초안 건전성 검사 결과 (초안을 만들지 않았으면 null)
  final TrajectorySanityReport? trajectorySanity;
  // 궤적이 있어도 발사로 보지 않은 사유 (없으면 null)
  final String? launchRejectionReason;
  // 끝까지 추적한 기록 (연결 점이 모자라 추적하지 않았으면 null)
  final FlightTrace? flightTrace;
  // 약한 근거의 정지 공에서 나온 후보 (확정하지 않음)
  final bool isWeakRestBall;
  // 타구 모양 분류 (발사가 아니면 null)
  final ShotShape? shotShape;
  // 정지 물체가 공인지의 판정과 단서 값
  final RestObjectJudgement? restObject;
  // 원본 해상도 발밑 영역에서 정지 공과 사라짐을 확인한 타구
  final bool isFootRegionVerified;
  // 모델 비행 연쇄를 공이 아닌 것으로 보고 버림: 규칙 경로 점은 충분히 길 때만 대체 (#430)
  final bool isModelFlightDiscarded;
  // 긴 공백 뒤의 비행 점을 버림: 착지점은 정점/거리 비율이 현실 범위일 때만 (#395)
  final bool isFlightTailDroppedAfterGap;
  // 비행 모델 점의 평균 확률이 높음: 점이 적어도 착지 예측을 인정하는 근거
  final bool isStrongLaunchFlight;
  // 대체 경로 타구의 발사 비행이 미덥지 않음: 확정하지 않고 후보로만 보임
  final bool isDoubtfulFallback;

  /// 발밑 영역 확인을 표시한 사본 (정지 물체 판정은 저해상도 기준이라 버림)
  ImpactCandidate verifiedByFootRegion(double verifiedConfidence) =>
      ImpactCandidate(
        timeSeconds: timeSeconds,
        confidence: verifiedConfidence,
        kind: kind,
        ballX: ballX,
        ballY: ballY,
        trackPoints: trackPoints,
        draftPoints: draftPoints,
        isSlowMotionSuspected: isSlowMotionSuspected,
        hasMeaningfulSoundCandidate: hasMeaningfulSoundCandidate,
        clickScore: clickScore,
        screenSpeedDiametersPerSecond: screenSpeedDiametersPerSecond,
        launchSpeedMetersPerSecond: launchSpeedMetersPerSecond,
        launchElevationDegrees: launchElevationDegrees,
        backspinRpm: backspinRpm,
        clubCategory: clubCategory,
        trajectorySanity: trajectorySanity,
        flightTrace: flightTrace,
        shotShape: shotShape,
        isFootRegionVerified: true,
        isFlightTailDroppedAfterGap: isFlightTailDroppedAfterGap,
        isStrongLaunchFlight: isStrongLaunchFlight,
      );

  /// 비행 점 관측 선으로 바꾼 사본: 발사 + 관측 점만 (초안·초안 기반 추적·모양·건전성은 버림, 발사 조건은 유지)
  ImpactCandidate withObservedFlightPoints(List<TimedScreenPoint> points) =>
      ImpactCandidate(
        timeSeconds: timeSeconds,
        confidence: confidence,
        kind: ImpactCandidateKind.ballLaunch,
        ballX: ballX,
        ballY: ballY,
        trackPoints: points,
        isSlowMotionSuspected: isSlowMotionSuspected,
        hasMeaningfulSoundCandidate: hasMeaningfulSoundCandidate,
        clickScore: clickScore,
        screenSpeedDiametersPerSecond: screenSpeedDiametersPerSecond,
        launchSpeedMetersPerSecond: launchSpeedMetersPerSecond,
        launchElevationDegrees: launchElevationDegrees,
        backspinRpm: backspinRpm,
        clubCategory: clubCategory,
        isFootRegionVerified: isFootRegionVerified,
      );

  /// 확정에서 빼는 표시를 단 사본 (값은 그대로)
  ImpactCandidate markedDoubtfulFallback() => ImpactCandidate(
    timeSeconds: timeSeconds,
    confidence: confidence,
    kind: kind,
    ballX: ballX,
    ballY: ballY,
    trackPoints: trackPoints,
    draftPoints: draftPoints,
    isSlowMotionSuspected: isSlowMotionSuspected,
    hasMeaningfulSoundCandidate: hasMeaningfulSoundCandidate,
    clickScore: clickScore,
    screenSpeedDiametersPerSecond: screenSpeedDiametersPerSecond,
    launchSpeedMetersPerSecond: launchSpeedMetersPerSecond,
    launchElevationDegrees: launchElevationDegrees,
    backspinRpm: backspinRpm,
    clubCategory: clubCategory,
    trajectorySanity: trajectorySanity,
    launchRejectionReason: launchRejectionReason,
    flightTrace: flightTrace,
    isWeakRestBall: isWeakRestBall,
    shotShape: shotShape,
    restObject: restObject,
    isFootRegionVerified: isFootRegionVerified,
    isModelFlightDiscarded: isModelFlightDiscarded,
    isFlightTailDroppedAfterGap: isFlightTailDroppedAfterGap,
    isStrongLaunchFlight: isStrongLaunchFlight,
    isDoubtfulFallback: true,
  );
}
