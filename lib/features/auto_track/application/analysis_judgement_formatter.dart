import 'package:ballpen_shot/features/auto_track/domain/analysis_judgement.dart';

/// 판단값 > 진단 요약 줄 (의견 보내기 진단·개발자 도구 복사·분석 계측 공통 형식)
/// 후보 한 건을 여러 줄로 나눔: 줄 길이 제한(300자)에 판정이 잘리지 않게
abstract final class AnalysisJudgementFormatter {
  // 첫 줄 머리글: "analysis {영상 파일 이름}"
  static const String analysisHeaderPrefix = 'analysis ';
  // 후보 아래 줄 들여쓰기
  static const String _candidateDetailIndent = '  ';

  /// 분석 한 건: 머리글 > 영상·소리·탐색 줄 > 후보별 줄 > 단계 시간 > 결과
  static List<String> toSummaryLines(AnalysisJudgement judgement) => <String>[
    '$analysisHeaderPrefix${judgement.videoFileName}',
    ...judgement.contextLines,
    for (final AnalysisCandidateJudgement candidate in judgement.candidates)
      ...describeCandidate(candidate),
    if (judgement.stageMilliseconds.isNotEmpty)
      'stage ms : ${judgement.stageMilliseconds.entries.map((MapEntry<String, int> stage) => '${stage.key}=${stage.value}').join(' ')}',
    describeResult(judgement),
  ];

  /// 결과 줄: success 는 타구 수, failed 는 오류, cancelled 는 그대로 > 뒤에 기기 상태
  static String describeResult(AnalysisJudgement judgement) {
    final String outcomeText = _describeOutcome(judgement);
    final String? deviceSummary = judgement.deviceSummary;
    return deviceSummary == null ? outcomeText : '$outcomeText $deviceSummary';
  }

  static String _describeOutcome(
    AnalysisJudgement judgement,
  ) => switch (judgement.outcome) {
    AnalysisJudgementOutcome.success =>
      'result : success confirmed=${judgement.confirmedShotCount ?? 0}'
          ' possible=${judgement.possibleShotCount ?? 0}',
    AnalysisJudgementOutcome.failed =>
      'result : failed'
          '${judgement.errorDescription == null ? '' : ' : ${judgement.errorDescription}'}',
    AnalysisJudgementOutcome.cancelled => 'result : cancelled',
  };

  /// 후보 줄 묶음: 머리 줄(시각·프레임·종류·모양·점수) > 추적 > 건전성 > 방향 > 판정 > 정지 물체
  static List<String> describeCandidate(AnalysisCandidateJudgement candidate) =>
      <String>[
        'candidate : t=${candidate.timeSeconds.toStringAsFixed(2)}s'
            ' frame=${candidate.frameIndex ?? 'none'}'
            ' kind=${candidate.kindName}'
            ' shape=${candidate.shapeName ?? 'none'}'
            ' confidence=${candidate.confidence.toStringAsFixed(2)}'
            ' click=${candidate.clickScore.toStringAsFixed(2)}'
            ' hasMeaningfulSound=${candidate.hasMeaningfulSound}',
        '${_candidateDetailIndent}track : ${describeTrack(candidate)}',
        '${_candidateDetailIndent}sanity : ${describeSanity(candidate)}',
        '${_candidateDetailIndent}direction : ${describeDirection(candidate)}',
        '${_candidateDetailIndent}decision : ${candidate.decision}',
        if (candidate.restObjectDescription case final String restObject)
          '${_candidateDetailIndent}rest object : $restObject',
      ];

  /// 추적: 발사 직후·초안 점 수, 끝까지 추적(연결+찾음, 놓침, 종료 사유), 화면 속도, 약한 정지 공, 슬로 모션 의심
  static String describeTrack(AnalysisCandidateJudgement candidate) =>
      'points=${candidate.trackPointCount}'
      ' draft=${candidate.draftPointCount}'
      ' ${candidate.hasFlightTrace ? 'tracked=${candidate.linkedFrameCount}+${candidate.foundFrameCount} missed=${candidate.missedFrameCount} trackEnd=${candidate.trackEndReasonName}' : 'tracked=none'}'
      ' screenSpeed=${candidate.screenSpeedDiametersPerSecond.toStringAsFixed(1)}d/s'
      ' isWeakRestBall=${candidate.isWeakRestBall}'
      ' slowMotion=${candidate.isSlowMotionSuspected}';

  /// 건전성: 검사 안 함 none, 이상 없음 ok, 이상 있음 보정 점 수·강등 사유·이상 목록
  static String describeSanity(AnalysisCandidateJudgement candidate) =>
      switch (candidate.sanityStatus) {
        CandidateSanityStatus.notChecked => 'none',
        CandidateSanityStatus.passed => 'ok',
        CandidateSanityStatus.corrected =>
          'corrected:${candidate.correctedPointCount}'
              ' demotion:${candidate.demotionReason ?? 'none'}'
              ' issues:[${candidate.sanityIssues.join(' ; ')}]',
      };

  /// 방향: 발사 각도, 방향 꺾임 이상, 발사로 보지 않은 사유
  static String describeDirection(AnalysisCandidateJudgement candidate) =>
      'elevation=${candidate.launchElevationDegrees?.toStringAsFixed(1) ?? 'none'}'
      ' reversals=${candidate.directionIssues.isEmpty ? 'none' : '[${candidate.directionIssues.join(' ; ')}]'}'
      '${candidate.launchRejectionReason == null ? '' : ' rejectedLaunch=${candidate.launchRejectionReason}'}';
}
