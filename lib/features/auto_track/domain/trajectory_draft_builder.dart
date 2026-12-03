import 'flight_projector.dart';
import 'impact_candidate.dart';
import 'launch_condition_estimator.dart';
import 'launch_motion_fitter.dart';
import 'trajectory_sanity_checker.dart';

/// 궤적 초안: 공 위치 > 영상에서 잡힌 발사 직후 점 > 물리 비행의 정점·하강·낙하
/// 영상에서 끝까지 쫓지 않고 임팩트 직후 몇 프레임의 방향·속도에 비행 물리식을 적용
/// 화면 밖·영상 끝 뒤로 이어져도 끝내지 않고 착지까지 점을 만듦 (그리기에서 화면 밖은 잘림, #84)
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
  /// observedPointLimit: 초안에 넣을 관측 점 수 상한 (끝까지 추적한 점은 더 많이 넣음)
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
    int observedPointLimit = observedPointCount,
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
      observedPointLimit: observedPointLimit,
    );
    if (assembly.draft.isEmpty) {
      return const TrajectorySanityReport.unchanged(<TimedScreenPoint>[]);
    }
    // 검사는 화면 안·영상 안 앞부분만 (화면 밖 하강 구간은 좌우 편차·꺾임 기준 밖)
    final int checkedCount = _countOnScreenPrefix(
      assembly.draft,
      videoDurationSeconds,
    );
    final TrajectorySanityReport report = TrajectorySanityChecker.check(
      draft: assembly.draft.sublist(0, checkedCount),
      observedCount: assembly.observedCount,
      ballDiameterPixels: ballDiameterPixels,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
      physicsPointAt: assembly.physicsPointAt,
      physicsStartPoint: assembly.physicsStartPoint,
    );
    if (report.isDemoted || checkedCount == assembly.draft.length) {
      return report;
    }
    return report.withTailPoints(assembly.draft.sublist(checkedCount));
  }

  /// 앞에서부터 화면 안이고 영상 길이 안인 점 수
  static int _countOnScreenPrefix(
    List<TimedScreenPoint> draft,
    double videoDurationSeconds,
  ) {
    int count = 0;
    while (count < draft.length &&
        _isOnScreen(draft[count]) &&
        draft[count].timeSeconds <= videoDurationSeconds) {
      count++;
    }
    return count;
  }

  static bool _isOnScreen(TimedScreenPoint point) =>
      point.x >= 0 && point.x <= 1 && point.y >= 0 && point.y <= 1;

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
    observedPointLimit: observedPointCount,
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
    required int observedPointLimit,
  }) {
    final FlightProjector projector = FlightProjector(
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
      observedPointLimit: observedPointLimit,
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
    required FlightProjector projector,
    required int observedPointLimit,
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
    for (final TimedScreenPoint observed in _pickSpread(
      trackPoints,
      observedPointLimit,
    )) {
      if (observed.timeSeconds - draft.last.timeSeconds >=
              minimumPointGapSeconds &&
          projector.isVisible(observed)) {
        draft.add(observed);
      }
    }
    return draft;
  }

  /// 마지막 관측 시각 뒤는 물리 비행: 정점까지 2점, 낙하까지 3점 (화면 밖도 포함, 투영이 깨지는 지점에서만 끝)
  static void _addSimulatedPoints(
    List<TimedScreenPoint> draft,
    FlightProjector projector,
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
      if (projector.isDrawable(keyPoint)) {
        draft.add(keyPoint);
        previousIndex = keyIndex;
        continue;
      }
      // 그릴 수 있는 마지막 표본을 끝점으로
      final int lastDrawableIndex = projector.findLastDrawableSampleIndex(
        previousIndex,
        keyIndex,
      );
      final TimedScreenPoint lastDrawablePoint = projector.project(
        lastDrawableIndex,
      );
      if (lastDrawableIndex > previousIndex &&
          lastDrawablePoint.timeSeconds - draft.last.timeSeconds >=
              minimumPointGapSeconds) {
        draft.add(lastDrawablePoint);
      }
      break;
    }
  }

  static double _min(double first, double second) =>
      first < second ? first : second;

  /// 관측 점에서 처음과 마지막을 포함해 limit개를 고르게 뽑음
  static List<TimedScreenPoint> _pickSpread(
    List<TimedScreenPoint> points,
    int limit,
  ) {
    if (points.length <= limit) return points;
    return <TimedScreenPoint>[
      for (int pickIndex = 0; pickIndex < limit; pickIndex++)
        points[(pickIndex * (points.length - 1) / (limit - 1)).round()],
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
