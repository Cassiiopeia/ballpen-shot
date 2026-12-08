import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_candidate_mapper.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';

/// 판정이 끝난 타구를 분석 중에 먼저 내보냄 (#314): 비행 점 있음 + 확정 조건 > 화면용 후보 (같은 순간은 한 번)
/// 초안은 카메라 움직임·비행 잇기·착지 전 모습이고 저장하지 않음 (최종 결과가 대신함)
class DraftShotPublisher {
  DraftShotPublisher({required this.run, required this.videoInfo});

  final AutoTrackRun run;
  final SwingVideoInfo videoInfo;
  // 내보낸 타구의 임팩트 시각 (초)
  final List<double> _publishedSeconds = <double>[];

  void publish(ImpactCandidate candidate) {
    final bool isSameMomentPublished = _publishedSeconds.any(
      (double seconds) =>
          (seconds - candidate.timeSeconds).abs() <=
          ImpactConfidenceScorer.sameMomentSeconds,
    );
    if (isSameMomentPublished ||
        candidate.trackPoints.isEmpty ||
        !ImpactConfidenceScorer.isConfirmedShot(candidate)) {
      return;
    }
    _publishedSeconds.add(candidate.timeSeconds);
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'draft shot : t=${candidate.timeSeconds.toStringAsFixed(2)}s'
      ' points=${candidate.trackPoints.length}',
    );
    run.publishDraftShot(
      AutoTrackCandidateMapper.toCandidate(
        candidate,
        Duration(
          microseconds:
              (videoInfo.durationSeconds * Duration.microsecondsPerSecond)
                  .round(),
        ),
        frameWidth: videoInfo.analysisWidth,
        frameHeight: videoInfo.analysisHeight,
      ),
    );
  }
}
