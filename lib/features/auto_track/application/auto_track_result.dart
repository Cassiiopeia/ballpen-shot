import 'package:ballpen_shot/features/auto_track/domain/flight_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/shot_shape.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

/// 화면에 내놓는 타구 후보: 임팩트 시각, 신뢰도, 적용할 점, 진단값
class AutoTrackCandidate {
  const AutoTrackCandidate({
    required this.impactTime,
    required this.confidence,
    required this.kind,
    required this.points,
    required this.launchPoints,
    required this.hasTrajectoryDraft,
    this.isObservedTrack = false,
    required this.clickScore,
    required this.screenSpeedDiametersPerSecond,
    required this.launchSpeedMetersPerSecond,
    required this.isSlowMotionSuspected,
    this.launchElevationDegrees,
    this.backspinRpm,
    this.clubCategoryName,
    this.flightTrace,
    this.shotShape,
    this.cameraMotion,
    this.virtualSpans = const <TrajectoryVirtualSpan>[],
    this.visibleUntil,
    this.extrapolatedTail,
    this.isFlightTailDroppedAfterGap = false,
    this.isStrongLaunchFlight = false,
  });

  final Duration impactTime;
  final double confidence;
  final ImpactCandidateKind kind;
  // 편집기에 올릴 점: 궤적 초안, 없으면 잡힌 경로에서 고른 점·발사 직후 점 또는 공 위치 한 점
  final List<TrajectoryPoint> points;
  // 발사 직후 영상에서 실제로 잡힌 공 위치
  final List<TrajectoryPoint> launchPoints;
  final bool hasTrajectoryDraft;
  // points가 잡힌 공 경로를 평활해 고른 점 (곡선이 점을 매끄럽게 지남)
  final bool isObservedTrack;
  // 진단값: 타구음 점수(0..1), 초반 화면 속도(공 지름/초), 추정 발사 속도(m/s)
  final double clickScore;
  final double screenSpeedDiametersPerSecond;
  final double? launchSpeedMetersPerSecond;
  final bool isSlowMotionSuspected;
  // 궤적 초안에 쓴 발사각(도), 백스핀(rpm), 클럽 구간 이름 (초안이 없으면 null)
  final double? launchElevationDegrees;
  final double? backspinRpm;
  final String? clubCategoryName;
  // 끝까지 추적한 기록 (디버그 표시용, 추적하지 않았으면 null)
  final FlightTrace? flightTrace;
  // 타구 모양 (발사가 아니면 null, ground는 점을 그대로 지나는 선)
  final ShotShape? shotShape;
  // 임팩트 프레임 기준 카메라 움직임 (#135, 고정 카메라·정합 실패면 null). points는 각 시각 프레임 좌표 그대로
  final CameraMotionTrack? cameraMotion;
  // 가상 구간 (#177): 안쪽 points는 추정으로 이은 점 (옅게 그림, 정확도 지표 제외)
  final List<TrajectoryVirtualSpan> virtualSpans;
  // 이 시각부터 선·임팩트 점 숨김 (#177 장면 컷, null = 끝까지)
  final Duration? visibleUntil;
  // 물리 외삽 꼬리 (#249): 이 시각 뒤 points는 원근 비행 맞춤으로 이은 점 (null = 외삽 없음)
  final TrajectoryExtrapolatedTail? extrapolatedTail;
  // 긴 공백 뒤의 비행 점을 버린 타구 (착지 외삽 조건 강화, #395)
  final bool isFlightTailDroppedAfterGap;
  final bool isStrongLaunchFlight;

  /// 카메라 움직임만 붙인 후보 (나머지 값은 그대로)
  AutoTrackCandidate withCameraMotion(CameraMotionTrack? motion) =>
      withFlightGapBridge(
        points: points,
        cameraMotion: motion,
        virtualSpans: virtualSpans,
        visibleUntil: visibleUntil,
      );

  /// 끊긴 비행 잇기·장면 컷 결과로 점·카메라 움직임·가상 구간·숨김 시각을 바꾼 후보 (진단값·외삽 꼬리는 그대로)
  AutoTrackCandidate withFlightGapBridge({
    required List<TrajectoryPoint> points,
    required CameraMotionTrack? cameraMotion,
    required List<TrajectoryVirtualSpan> virtualSpans,
    required Duration? visibleUntil,
  }) => withLandingTail(
    points: points,
    cameraMotion: cameraMotion,
    virtualSpans: virtualSpans,
    visibleUntil: visibleUntil,
    extrapolatedTail: extrapolatedTail,
  );

  /// 착지 외삽 결과로 점·가상 구간·외삽 꼬리까지 바꾼 후보 (진단값은 그대로)
  AutoTrackCandidate withLandingTail({
    required List<TrajectoryPoint> points,
    required CameraMotionTrack? cameraMotion,
    required List<TrajectoryVirtualSpan> virtualSpans,
    required Duration? visibleUntil,
    required TrajectoryExtrapolatedTail? extrapolatedTail,
  }) => AutoTrackCandidate(
    impactTime: impactTime,
    confidence: confidence,
    kind: kind,
    points: points,
    launchPoints: launchPoints,
    hasTrajectoryDraft: hasTrajectoryDraft,
    isObservedTrack: isObservedTrack,
    clickScore: clickScore,
    screenSpeedDiametersPerSecond: screenSpeedDiametersPerSecond,
    launchSpeedMetersPerSecond: launchSpeedMetersPerSecond,
    isSlowMotionSuspected: isSlowMotionSuspected,
    launchElevationDegrees: launchElevationDegrees,
    backspinRpm: backspinRpm,
    clubCategoryName: clubCategoryName,
    flightTrace: flightTrace,
    shotShape: shotShape,
    cameraMotion: cameraMotion,
    virtualSpans: virtualSpans,
    visibleUntil: visibleUntil,
    extrapolatedTail: extrapolatedTail,
    isFlightTailDroppedAfterGap: isFlightTailDroppedAfterGap,
    isStrongLaunchFlight: isStrongLaunchFlight,
  );
}

/// 자동 감지 결과: 확인된 타구와 후보(둘 다 시간순), 단계별 소요 시간(ms)
class AutoTrackResult {
  const AutoTrackResult({
    required this.confirmedShots,
    required this.possibleShots,
    required this.framesPerSecond,
    required this.stageMilliseconds,
    this.videoDurationSeconds = 0,
  });

  // 공이 사라지고 발사 궤적까지 확인된 타구 (궤적을 바로 만듦)
  final List<AutoTrackCandidate> confirmedShots;
  // 근거가 부족한 후보 (스크러버에 표시만)
  final List<AutoTrackCandidate> possibleShots;
  final double framesPerSecond;
  final Map<String, int> stageMilliseconds;
  // 분석한 영상 길이 (초, 0 이면 모름: 대역·저장 결과) > 기기 분석 속도 기록용
  final double videoDurationSeconds;

  /// 요약 판정: 확인된 타구가 있으면 auto, 후보만 있으면 review, 없으면 manual
  ImpactDecision get decision {
    if (confirmedShots.isNotEmpty) return ImpactDecision.auto;
    return possibleShots.isNotEmpty
        ? ImpactDecision.review
        : ImpactDecision.manual;
  }

  /// 신뢰도가 가장 높은 것 (없으면 null)
  AutoTrackCandidate? get bestCandidate {
    AutoTrackCandidate? best;
    for (final AutoTrackCandidate candidate in <AutoTrackCandidate>[
      ...confirmedShots,
      ...possibleShots,
    ]) {
      if (best == null || candidate.confidence > best.confidence) {
        best = candidate;
      }
    }
    return best;
  }
}
