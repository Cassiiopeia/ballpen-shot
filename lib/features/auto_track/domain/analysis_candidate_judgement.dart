import 'impact_candidate.dart';
import 'judgement_json_values.dart';
import 'trajectory_sanity_report.dart';

/// 궤적 건전성 검사 결과: notChecked 검사 안 함, passed 이상 없음, corrected 이상 있어 보정(강등 포함)
enum CandidateSanityStatus { notChecked, passed, corrected }

/// 후보 한 건의 판단값: 시각·프레임, 종류·타구 모양, 단서별 점수, 추적 점 수, 건전성·방향, 판정·강등 사유, 정지 물체
class AnalysisCandidateJudgement {
  const AnalysisCandidateJudgement({
    required this.timeSeconds,
    required this.kindName,
    required this.decision,
    this.frameIndex,
    this.shapeName,
    this.confidence = 0,
    this.clickScore = 0,
    this.hasMeaningfulSound = false,
    this.screenSpeedDiametersPerSecond = 0,
    this.isWeakRestBall = false,
    this.isSlowMotionSuspected = false,
    this.trackPointCount = 0,
    this.draftPointCount = 0,
    this.linkedFrameCount,
    this.foundFrameCount,
    this.missedFrameCount,
    this.trackEndReasonName,
    this.sanityStatus = CandidateSanityStatus.notChecked,
    this.correctedPointCount = 0,
    this.sanityIssues = const <String>[],
    this.directionIssues = const <String>[],
    this.launchElevationDegrees,
    this.launchRejectionReason,
    this.demotionReason,
    this.restObjectDescription,
  });

  /// 후보 > 판단값 (framesPerSecond 를 모르면 프레임 번호 없음)
  factory AnalysisCandidateJudgement.fromCandidate(
    ImpactCandidate candidate, {
    required String decision,
    double? framesPerSecond,
  }) {
    final TrajectorySanityReport? sanity = candidate.trajectorySanity;
    return AnalysisCandidateJudgement(
      timeSeconds: candidate.timeSeconds,
      frameIndex: framesPerSecond == null
          ? null
          : (candidate.timeSeconds * framesPerSecond).round(),
      kindName: candidate.kind.name,
      shapeName: candidate.shotShape?.name,
      confidence: candidate.confidence,
      clickScore: candidate.clickScore,
      hasMeaningfulSound: candidate.hasMeaningfulSoundCandidate,
      screenSpeedDiametersPerSecond: candidate.screenSpeedDiametersPerSecond,
      isWeakRestBall: candidate.isWeakRestBall,
      isSlowMotionSuspected: candidate.isSlowMotionSuspected,
      trackPointCount: candidate.trackPoints.length,
      draftPointCount: candidate.draftPoints.length,
      linkedFrameCount: candidate.flightTrace?.linkedFrameCount,
      foundFrameCount: candidate.flightTrace?.foundFrameCount,
      missedFrameCount: candidate.flightTrace?.missedFrameCount,
      trackEndReasonName: candidate.flightTrace?.endReason.name,
      sanityStatus: sanity == null
          ? CandidateSanityStatus.notChecked
          : sanity.hasIssue
          ? CandidateSanityStatus.corrected
          : CandidateSanityStatus.passed,
      correctedPointCount: sanity?.correctedPointCount ?? 0,
      sanityIssues: sanity?.issueDescriptions ?? const <String>[],
      directionIssues: sanity?.directionIssueDescriptions ?? const <String>[],
      launchElevationDegrees: candidate.launchElevationDegrees,
      launchRejectionReason: candidate.launchRejectionReason,
      demotionReason: sanity?.demotionReason,
      restObjectDescription: candidate.restObject?.describe(),
      decision: decision,
    );
  }

  final double timeSeconds;
  // 영상 프레임 번호 (시각 x fps 반올림, 영상 정보를 못 읽었으면 null)
  final int? frameIndex;
  // ImpactCandidateKind 이름: ballLaunch, ballMoved
  final String kindName;
  // ShotShape 이름 (분류 안 함 null)
  final String? shapeName;
  final double confidence;
  // 타구음 점수 0..1
  final double clickScore;
  final bool hasMeaningfulSound;
  // 화면 속도 (공 지름/초)
  final double screenSpeedDiametersPerSecond;
  final bool isWeakRestBall;
  final bool isSlowMotionSuspected;
  // 발사 직후 점 수, 궤적 초안 점 수
  final int trackPointCount;
  final int draftPointCount;
  // 끝까지 추적: 연결 프레임, 예측 창에서 찾은 프레임, 놓친 프레임, 종료 사유 (추적 안 함 null)
  final int? linkedFrameCount;
  final int? foundFrameCount;
  final int? missedFrameCount;
  final String? trackEndReasonName;
  final CandidateSanityStatus sanityStatus;
  // 물리 모델 점으로 바꾸거나 뺀 관측 점 수
  final int correctedPointCount;
  // 건전성 첫 검사 이상 사유 전체 (방향 꺾임 포함)
  final List<String> sanityIssues;
  // 방향 판정: 좌우·위아래 방향 꺾임 이상만 (없으면 빈 목록)
  final List<String> directionIssues;
  // 발사 각도 (도, 추정 못 하면 null)
  final double? launchElevationDegrees;
  // 발사로 보지 않은 사유 (발사 확인이면 null)
  final String? launchRejectionReason;
  // 건전성 강등 사유 (강등 아니면 null)
  final String? demotionReason;
  // 판정: confirmed, possible, demoted to possible (사유), dropped (...)
  final String decision;
  // 정지 물체 판정과 단서 값: "ball contrast=95 ..."
  final String? restObjectDescription;

  bool get hasFlightTrace => trackEndReasonName != null;

  // JSON 키
  static const String _timeSecondsKey = 'timeSeconds';
  static const String _frameIndexKey = 'frameIndex';
  static const String _kindKey = 'kind';
  static const String _shapeKey = 'shape';
  static const String _confidenceKey = 'confidence';
  static const String _clickScoreKey = 'clickScore';
  static const String _hasMeaningfulSoundKey = 'hasMeaningfulSound';
  static const String _screenSpeedKey = 'screenSpeedDiametersPerSecond';
  static const String _isWeakRestBallKey = 'isWeakRestBall';
  static const String _isSlowMotionSuspectedKey = 'isSlowMotionSuspected';
  static const String _trackPointCountKey = 'trackPointCount';
  static const String _draftPointCountKey = 'draftPointCount';
  static const String _linkedFrameCountKey = 'linkedFrameCount';
  static const String _foundFrameCountKey = 'foundFrameCount';
  static const String _missedFrameCountKey = 'missedFrameCount';
  static const String _trackEndReasonKey = 'trackEndReason';
  static const String _sanityStatusKey = 'sanityStatus';
  static const String _correctedPointCountKey = 'correctedPointCount';
  static const String _sanityIssuesKey = 'sanityIssues';
  static const String _directionIssuesKey = 'directionIssues';
  static const String _launchElevationKey = 'launchElevationDegrees';
  static const String _launchRejectionReasonKey = 'launchRejectionReason';
  static const String _demotionReasonKey = 'demotionReason';
  static const String _decisionKey = 'decision';
  static const String _restObjectKey = 'restObject';

  Map<String, Object?> toJson() => <String, Object?>{
    _timeSecondsKey: timeSeconds,
    _frameIndexKey: frameIndex,
    _kindKey: kindName,
    _shapeKey: shapeName,
    _confidenceKey: confidence,
    _clickScoreKey: clickScore,
    _hasMeaningfulSoundKey: hasMeaningfulSound,
    _screenSpeedKey: screenSpeedDiametersPerSecond,
    _isWeakRestBallKey: isWeakRestBall,
    _isSlowMotionSuspectedKey: isSlowMotionSuspected,
    _trackPointCountKey: trackPointCount,
    _draftPointCountKey: draftPointCount,
    _linkedFrameCountKey: linkedFrameCount,
    _foundFrameCountKey: foundFrameCount,
    _missedFrameCountKey: missedFrameCount,
    _trackEndReasonKey: trackEndReasonName,
    _sanityStatusKey: sanityStatus.name,
    _correctedPointCountKey: correctedPointCount,
    _sanityIssuesKey: sanityIssues,
    _directionIssuesKey: directionIssues,
    _launchElevationKey: launchElevationDegrees,
    _launchRejectionReasonKey: launchRejectionReason,
    _demotionReasonKey: demotionReason,
    _decisionKey: decision,
    _restObjectKey: restObjectDescription,
  };

  /// JSON > 판단값 (시각이 없으면 null, 그 외 빠진 값은 기본값)
  static AnalysisCandidateJudgement? fromJson(Object? json) {
    if (json is! Map) return null;
    final double? timeSeconds = JudgementJsonValues.readDouble(
      json[_timeSecondsKey],
    );
    if (timeSeconds == null) return null;
    return AnalysisCandidateJudgement(
      timeSeconds: timeSeconds,
      frameIndex: JudgementJsonValues.readInt(json[_frameIndexKey]),
      kindName: JudgementJsonValues.readString(json[_kindKey]) ?? 'unknown',
      shapeName: JudgementJsonValues.readString(json[_shapeKey]),
      confidence: JudgementJsonValues.readDouble(json[_confidenceKey]) ?? 0,
      clickScore: JudgementJsonValues.readDouble(json[_clickScoreKey]) ?? 0,
      hasMeaningfulSound: JudgementJsonValues.isTrueValue(
        json[_hasMeaningfulSoundKey],
      ),
      screenSpeedDiametersPerSecond:
          JudgementJsonValues.readDouble(json[_screenSpeedKey]) ?? 0,
      isWeakRestBall: JudgementJsonValues.isTrueValue(json[_isWeakRestBallKey]),
      isSlowMotionSuspected: JudgementJsonValues.isTrueValue(
        json[_isSlowMotionSuspectedKey],
      ),
      trackPointCount:
          JudgementJsonValues.readInt(json[_trackPointCountKey]) ?? 0,
      draftPointCount:
          JudgementJsonValues.readInt(json[_draftPointCountKey]) ?? 0,
      linkedFrameCount: JudgementJsonValues.readInt(json[_linkedFrameCountKey]),
      foundFrameCount: JudgementJsonValues.readInt(json[_foundFrameCountKey]),
      missedFrameCount: JudgementJsonValues.readInt(json[_missedFrameCountKey]),
      trackEndReasonName: JudgementJsonValues.readString(
        json[_trackEndReasonKey],
      ),
      sanityStatus: _readSanityStatus(json[_sanityStatusKey]),
      correctedPointCount:
          JudgementJsonValues.readInt(json[_correctedPointCountKey]) ?? 0,
      sanityIssues: JudgementJsonValues.readStringList(json[_sanityIssuesKey]),
      directionIssues: JudgementJsonValues.readStringList(
        json[_directionIssuesKey],
      ),
      launchElevationDegrees: JudgementJsonValues.readDouble(
        json[_launchElevationKey],
      ),
      launchRejectionReason: JudgementJsonValues.readString(
        json[_launchRejectionReasonKey],
      ),
      demotionReason: JudgementJsonValues.readString(json[_demotionReasonKey]),
      decision: JudgementJsonValues.readString(json[_decisionKey]) ?? 'unknown',
      restObjectDescription: JudgementJsonValues.readString(
        json[_restObjectKey],
      ),
    );
  }

  /// 이름 > 건전성 결과 (모르는 값은 검사 안 함)
  static CandidateSanityStatus _readSanityStatus(Object? statusValue) {
    for (final CandidateSanityStatus status in CandidateSanityStatus.values) {
      if (status.name == statusValue) return status;
    }
    return CandidateSanityStatus.notChecked;
  }
}
