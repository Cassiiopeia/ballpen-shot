import 'ball_flight_simulator.dart';
import 'impact_candidate.dart';
import 'launch_condition_estimator.dart';
import 'launch_motion_fitter.dart';
import 'trajectory_sanity_checker.dart';

/// 궤적 초안: 공 위치 > 영상에서 잡힌 발사 직후 점 > 물리 비행의 정점·하강·낙하
/// 영상에서 끝까지 쫓지 않고 임팩트 직후 몇 프레임의 방향·속도에 비행 물리식을 적용
/// 화면을 벗어나거나 영상 길이를 넘으면 그 직전에서 끝냄
abstract final class TrajectoryDraftBuilder {
  // 초안에 넣는 발사 직후 관측 점 수 (처음과 마지막 포함, 고르게)
  static const int observedPointCount = 4;
  // 물리 구간 점 위치: 마지막 관측 시각부터 정점까지, 정점부터 낙하까지의 표본 비율
  static const List<double> risingFractions = <double>[0.35, 1];
  static const List<double> fallingFractions = <double>[0.4, 0.75, 1];
  // 초안으로 인정할 최소 점 수
  static const int minimumDraftPointCount = 2;
  // 점 사이 최소 시간 간격 (초)
  static const double minimumPointGapSeconds = 0.02;

  /// 초안 조립 > 건전성 검사·보정 (이상이면 관측 점을 물리 모델 점으로, 안 되면 강등)
  /// ballDiameterPixels: 정지한 공 지름 (분석 해상도 픽셀)
  static TrajectorySanityReport buildWithSanity({
    required LaunchMotion motion,
    required LaunchCondition condition,
    required TimedScreenPoint ballPoint,
    required List<TimedScreenPoint> trackPoints,
    required int frameWidth,
    required int frameHeight,
    required double videoDurationSeconds,
    required double frameSeconds,
    required double ballDiameterPixels,
    double timeScale = 1,
  }) {
    final _DraftAssembly assembly = _assemble(
      motion: motion,
      condition: condition,
      ballPoint: ballPoint,
      trackPoints: trackPoints,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      videoDurationSeconds: videoDurationSeconds,
      frameSeconds: frameSeconds,
      timeScale: timeScale,
    );
    if (assembly.draft.isEmpty) {
      return const TrajectorySanityReport.unchanged(<TimedScreenPoint>[]);
    }
    return TrajectorySanityChecker.check(
      draft: assembly.draft,
      observedCount: assembly.observedCount,
      ballDiameterPixels: ballDiameterPixels,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      physicsPointAt: assembly.physicsPointAt,
      physicsStartPoint: assembly.physicsStartPoint,
    );
  }

  /// 검사 없이 조립만 (trackPoints: 발사 직후 잡힌 공 위치, 정규화 좌표, 시간순)
  /// timeScale: 재생 시간 / 실제 시간 (슬로모션 배율, 보통 1)
  static List<TimedScreenPoint> build({
    required LaunchMotion motion,
    required LaunchCondition condition,
    required TimedScreenPoint ballPoint,
    required List<TimedScreenPoint> trackPoints,
    required int frameWidth,
    required int frameHeight,
    required double videoDurationSeconds,
    required double frameSeconds,
    double timeScale = 1,
  }) => _assemble(
    motion: motion,
    condition: condition,
    ballPoint: ballPoint,
    trackPoints: trackPoints,
    frameWidth: frameWidth,
    frameHeight: frameHeight,
    videoDurationSeconds: videoDurationSeconds,
    frameSeconds: frameSeconds,
    timeScale: timeScale,
  ).draft;

  /// 초안 조립: 시작점 + 관측 점 > 물리 비행 점 (점이 모자라면 빈 초안)
  static _DraftAssembly _assemble({
    required LaunchMotion motion,
    required LaunchCondition condition,
    required TimedScreenPoint ballPoint,
    required List<TimedScreenPoint> trackPoints,
    required int frameWidth,
    required int frameHeight,
    required double videoDurationSeconds,
    required double frameSeconds,
    required double timeScale,
  }) {
    final _FlightProjector projector = _FlightProjector(
      motion: motion,
      condition: condition,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      videoDurationSeconds: videoDurationSeconds,
      timeScale: timeScale,
    );
    final List<TimedScreenPoint> draft = _startWithObservedPoints(
      motion: motion,
      ballPoint: ballPoint,
      trackPoints: trackPoints,
      frameSeconds: frameSeconds,
      projector: projector,
    );
    final int observedCount = draft.length - 1;
    _addSimulatedPoints(draft, projector);
    return (
      draft: draft.length < minimumDraftPointCount
          ? const <TimedScreenPoint>[]
          : draft,
      observedCount: observedCount,
      physicsPointAt: projector.physicsPointAt,
      physicsStartPoint: projector.project(0),
    );
  }

  /// 시작점 + 관측 점 (영상에 실제로 찍힌 위치라 그대로 지남)
  /// 시작 시각은 첫 관측 프레임의 한 프레임 전 이하 (그 프레임까지 공은 제자리에 찍혀 있음)
  static List<TimedScreenPoint> _startWithObservedPoints({
    required LaunchMotion motion,
    required TimedScreenPoint ballPoint,
    required List<TimedScreenPoint> trackPoints,
    required double frameSeconds,
    required _FlightProjector projector,
  }) {
    final double startTimeSeconds = trackPoints.isEmpty
        ? motion.startTimeSeconds
        : _min(
            motion.startTimeSeconds,
            trackPoints.first.timeSeconds - frameSeconds,
          );
    final List<TimedScreenPoint> draft = <TimedScreenPoint>[
      (timeSeconds: startTimeSeconds, x: ballPoint.x, y: ballPoint.y),
    ];
    for (final TimedScreenPoint observed in _pickSpread(trackPoints)) {
      if (observed.timeSeconds - draft.last.timeSeconds >=
              minimumPointGapSeconds &&
          projector.isVisible(observed)) {
        draft.add(observed);
      }
    }
    return draft;
  }

  /// 마지막 관측 시각 뒤는 물리 비행: 정점까지 2점, 낙하까지 3점 (화면을 벗어나면 직전 표본에서 끝)
  static void _addSimulatedPoints(
    List<TimedScreenPoint> draft,
    _FlightProjector projector,
  ) {
    final int firstSimulatedIndex = projector.findFirstSampleAfter(
      draft.last.timeSeconds,
    );
    final int apexIndex = projector.findApexSampleIndex(firstSimulatedIndex);
    final int lastIndex = projector.sampleCount - 1;
    final Set<int> keyIndices = <int>{
      for (final double fraction in risingFractions)
        firstSimulatedIndex +
            ((apexIndex - firstSimulatedIndex) * fraction).floor(),
      for (final double fraction in fallingFractions)
        apexIndex + ((lastIndex - apexIndex) * fraction).floor(),
    };
    int previousIndex = firstSimulatedIndex;
    for (final int keyIndex in keyIndices) {
      final TimedScreenPoint keyPoint = projector.project(keyIndex);
      if (keyPoint.timeSeconds - draft.last.timeSeconds <
          minimumPointGapSeconds) {
        continue;
      }
      if (projector.isVisible(keyPoint)) {
        draft.add(keyPoint);
        previousIndex = keyIndex;
        continue;
      }
      // 보이는 마지막 표본을 끝점으로
      final int lastVisibleIndex = projector.findLastVisibleSampleIndex(
        previousIndex,
        keyIndex,
      );
      final TimedScreenPoint lastVisiblePoint = projector.project(
        lastVisibleIndex,
      );
      if (lastVisibleIndex > previousIndex &&
          lastVisiblePoint.timeSeconds - draft.last.timeSeconds >=
              minimumPointGapSeconds) {
        draft.add(lastVisiblePoint);
      }
      break;
    }
  }

  static double _min(double first, double second) =>
      first < second ? first : second;

  /// 관측 점에서 처음과 마지막을 포함해 고르게 뽑음
  static List<TimedScreenPoint> _pickSpread(List<TimedScreenPoint> points) {
    if (points.length <= observedPointCount) return points;
    return <TimedScreenPoint>[
      for (int pickIndex = 0; pickIndex < observedPointCount; pickIndex++)
        points[(pickIndex * (points.length - 1) / (observedPointCount - 1))
            .round()],
    ];
  }
}

/// 조립 결과: 초안 점, 그 중 관측 점 수, 물리 모델 조회 함수, 물리 모델 시작 위치
typedef _DraftAssembly = ({
  List<TimedScreenPoint> draft,
  int observedCount,
  TimedScreenPoint? Function(double timeSeconds) physicsPointAt,
  TimedScreenPoint physicsStartPoint,
});

/// 비행 표본 > 화면 좌표: 표본 투영, 화면·영상 길이 안 판정, 정점·끝점 표본 찾기, 시각별 물리 위치 조회
class _FlightProjector {
  _FlightProjector({
    required this.motion,
    required this.condition,
    required this.frameWidth,
    required this.frameHeight,
    required this.videoDurationSeconds,
    required this.timeScale,
  }) : _samples = BallFlightSimulator.simulate(
         startPosition: motion.startPosition,
         startVelocity: condition.velocity,
         backspinRpm: condition.backspinRpm,
       );

  final LaunchMotion motion;
  final LaunchCondition condition;
  final int frameWidth;
  final int frameHeight;
  final double videoDurationSeconds;
  final double timeScale;
  final List<FlightSample> _samples;

  int get sampleCount => _samples.length;

  TimedScreenPoint project(int sampleIndex) {
    final FlightSample sample = _samples[sampleIndex];
    final double scale = motion.focalLengthPixels / sample.position.forward;
    return (
      timeSeconds: motion.startTimeSeconds + sample.elapsedSeconds * timeScale,
      x: (frameWidth / 2 + sample.position.right * scale) / frameWidth,
      y: (frameHeight / 2 - sample.position.up * scale) / frameHeight,
    );
  }

  bool isVisible(TimedScreenPoint point) =>
      point.x >= 0 &&
      point.x <= 1 &&
      point.y >= 0 &&
      point.y <= 1 &&
      point.timeSeconds <= videoDurationSeconds;

  /// 해당 시각 뒤 첫 표본 번호 (끝까지 없으면 마지막 표본)
  int findFirstSampleAfter(double timeSeconds) {
    int sampleIndex = 0;
    while (sampleIndex < _samples.length - 1 &&
        project(sampleIndex).timeSeconds <= timeSeconds) {
      sampleIndex++;
    }
    return sampleIndex;
  }

  /// 시작 표본부터 화면 y가 가장 작은(가장 높은) 표본 번호
  int findApexSampleIndex(int firstSampleIndex) {
    int apexIndex = firstSampleIndex;
    double apexY = double.infinity;
    for (
      int sampleIndex = firstSampleIndex;
      sampleIndex < _samples.length;
      sampleIndex++
    ) {
      final double screenY = project(sampleIndex).y;
      if (screenY < apexY) {
        apexY = screenY;
        apexIndex = sampleIndex;
      }
    }
    return apexIndex;
  }

  /// 이전 표본 다음부터 목표 표본 전까지 계속 보이는 마지막 표본 번호
  int findLastVisibleSampleIndex(int previousIndex, int keyIndex) {
    int lastVisibleIndex = previousIndex;
    for (
      int sampleIndex = previousIndex + 1;
      sampleIndex < keyIndex;
      sampleIndex++
    ) {
      if (!isVisible(project(sampleIndex))) break;
      lastVisibleIndex = sampleIndex;
    }
    return lastVisibleIndex;
  }

  /// 해당 시각의 물리 모델 위치 (표본 간격 기준 가장 가까운 표본, 범위 밖·화면 밖이면 null)
  TimedScreenPoint? physicsPointAt(double timeSeconds) {
    final double elapsedSeconds =
        (timeSeconds - motion.startTimeSeconds) / timeScale;
    if (elapsedSeconds < 0) return null;
    final int sampleIndex = (elapsedSeconds / BallFlightSimulator.stepSeconds)
        .round();
    if (sampleIndex >= _samples.length) return null;
    final TimedScreenPoint point = project(sampleIndex);
    return isVisible(point)
        ? (timeSeconds: timeSeconds, x: point.x, y: point.y)
        : null;
  }
}
