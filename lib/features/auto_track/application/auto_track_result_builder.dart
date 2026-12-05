import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_candidate_mapper.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_sanity_checker.dart';

/// 결과 조립: 후보 > 확인된 타구·후보 분류, 시간순 정렬, 판정 로그·진단 기록
abstract final class AutoTrackResultBuilder {
  // 로그 접두사
  static const String _logTag = 'auto track analyze';
  // 궤적 건전성 보정·강등 로그: [auto track sanity] ...
  static const String _sanityLogTag = 'auto track sanity';

  /// 후보 > 확인된 타구(발사 확인 + 신뢰도 높음)와 후보(그 아래)로 나눠 시간순 정렬
  static AutoTrackResult build(
    List<ImpactCandidate> candidates,
    SwingVideoInfo videoInfo,
    Map<String, int> stageMilliseconds,
    AnalysisDiagnosticsRecorder diagnostics,
  ) {
    final Duration videoDuration = Duration(
      microseconds: (videoInfo.durationSeconds * Duration.microsecondsPerSecond)
          .round(),
    );
    final List<AutoTrackCandidate> confirmedShots = <AutoTrackCandidate>[];
    final List<AutoTrackCandidate> possibleShots = <AutoTrackCandidate>[];
    for (final ImpactCandidate candidate
        in ImpactConfidenceScorer.rankCandidates(candidates)) {
      final AutoTrackCandidate mapped = AutoTrackCandidateMapper.toCandidate(
        candidate,
        videoDuration,
        frameWidth: videoInfo.analysisWidth,
        frameHeight: videoInfo.analysisHeight,
      );
      if (ImpactConfidenceScorer.isConfirmedShot(candidate)) {
        confirmedShots.add(mapped);
        _logCandidateDecision(candidate, 'confirmed', diagnostics);
      } else if (candidate.confidence >=
          ImpactConfidenceScorer.reviewConfidence) {
        possibleShots.add(mapped);
        _logCandidateDecision(
          candidate,
          _describeDemotion(candidate),
          diagnostics,
        );
      } else {
        _logCandidateDecision(
          candidate,
          'dropped (low confidence)',
          diagnostics,
        );
      }
    }
    int byTime(AutoTrackCandidate first, AutoTrackCandidate second) =>
        first.impactTime.compareTo(second.impactTime);
    return AutoTrackResult(
      confirmedShots: confirmedShots..sort(byTime),
      possibleShots: possibleShots..sort(byTime),
      framesPerSecond: videoInfo.framesPerSecond,
      stageMilliseconds: stageMilliseconds,
      videoDurationSeconds: videoInfo.durationSeconds,
    );
  }

  /// 후보가 확정이 아닌 이유: 건전성 강등, 발사 미확인·낮은 점수로 후보
  static String _describeDemotion(ImpactCandidate candidate) {
    final String? sanityDemotionReason =
        candidate.trajectorySanity?.demotionReason;
    if (sanityDemotionReason != null) {
      return 'demoted to possible (trajectory sanity: $sanityDemotionReason)';
    }
    return 'possible';
  }

  /// 후보 판정 한 줄: 시각, 종류, 신뢰도, 타구음 점수, 판정
  static void _logCandidateDecision(
    ImpactCandidate candidate,
    String decision,
    AnalysisDiagnosticsRecorder diagnostics,
  ) {
    diagnostics.recordCandidate(candidate, decision);
    _logTrajectorySanity(candidate);
    AppLogger.info(
      _logTag,
      'candidate : t=${candidate.timeSeconds.toStringAsFixed(2)}s'
      ' kind=${candidate.kind.name}'
      ' confidence=${candidate.confidence.toStringAsFixed(2)}'
      ' click=${candidate.clickScore.toStringAsFixed(2)}'
      ' meaningfulSound=${candidate.hasMeaningfulSoundCandidate}'
      '${candidate.launchRejectionReason == null ? '' : ' rejectedLaunch=${candidate.launchRejectionReason}'}'
      ' > $decision',
    );
  }

  /// 궤적 건전성 이상이 있었던 후보만: 이상 사유, 보정 전후 값, 강등 사유
  static void _logTrajectorySanity(ImpactCandidate candidate) {
    final TrajectorySanityReport? report = candidate.trajectorySanity;
    if (report == null || !report.hasIssue) return;
    final String candidateTime = candidate.timeSeconds.toStringAsFixed(2);
    AppLogger.warning(
      _sanityLogTag,
      't=${candidateTime}s issues : ${report.issueDescriptions.join(' ; ')}'
      ' corrected=${report.correctedPointCount}'
      ' demoted=${report.demotionReason ?? 'no'}',
    );
    for (final String note in report.correctionNotes) {
      AppLogger.info(_sanityLogTag, 't=${candidateTime}s $note');
    }
  }
}
