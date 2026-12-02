import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 화면에 내놓는 임팩트 후보: 시각, 신뢰도, 적용할 점, 장면 그림
class AutoTrackCandidate {
  const AutoTrackCandidate({
    required this.impactTime,
    required this.confidence,
    required this.kind,
    required this.points,
    required this.launchPoints,
    required this.hasTrajectoryDraft,
    required this.clickScore,
    required this.screenSpeedDiametersPerSecond,
    required this.launchSpeedMetersPerSecond,
    required this.isSlowMotionSuspected,
    this.previewImage,
  });

  final Duration impactTime;
  final double confidence;
  final ImpactCandidateKind kind;
  // 고르면 편집기에 올릴 점: 궤적 초안, 없으면 발사 직후 점 또는 공 위치 한 점
  final List<TrajectoryPoint> points;
  // 발사 직후 영상에서 실제로 잡힌 공 위치
  final List<TrajectoryPoint> launchPoints;
  final bool hasTrajectoryDraft;
  // 진단값: 타구음 점수(0..1), 초반 화면 속도(공 지름/초), 추정 발사 속도(m/s)
  final double clickScore;
  final double screenSpeedDiametersPerSecond;
  final double? launchSpeedMetersPerSecond;
  final bool isSlowMotionSuspected;
  // 후보 제시용 장면 그림 (인코딩된 이미지)
  final Uint8List? previewImage;

  AutoTrackCandidate withPreviewImage(Uint8List? image) => AutoTrackCandidate(
    impactTime: impactTime,
    confidence: confidence,
    kind: kind,
    points: points,
    launchPoints: launchPoints,
    hasTrajectoryDraft: hasTrajectoryDraft,
    clickScore: clickScore,
    screenSpeedDiametersPerSecond: screenSpeedDiametersPerSecond,
    launchSpeedMetersPerSecond: launchSpeedMetersPerSecond,
    isSlowMotionSuspected: isSlowMotionSuspected,
    previewImage: image,
  );
}

/// 자동 감지 결과: 판정, 신뢰도순 후보, 단계별 소요 시간(ms)
class AutoTrackResult {
  const AutoTrackResult({
    required this.decision,
    required this.candidates,
    required this.framesPerSecond,
    required this.stageMilliseconds,
  });

  final ImpactDecision decision;
  final List<AutoTrackCandidate> candidates;
  final double framesPerSecond;
  final Map<String, int> stageMilliseconds;

  AutoTrackCandidate? get bestCandidate =>
      candidates.isEmpty ? null : candidates.first;
}
