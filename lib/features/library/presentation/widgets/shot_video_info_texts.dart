import 'package:ballpen_shot/core/format/duration_label_formatter.dart';
import 'package:ballpen_shot/core/format/file_size_label_formatter.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_method_labeler.dart';
import 'package:ballpen_shot/features/library/application/shot_library_service.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_analysis_status_overlay.dart';

/// 정보 보기 한 줄: 이름 · 값
typedef ShotInfoRow = ({String label, String value});

/// 영상 정보 보기 문구: 칸 길이 표시, 영상 줄(길이·해상도·프레임률·크기·시각), 분석 줄(방식·결과·걸린 시간)
abstract final class ShotVideoInfoTexts {
  static const String title = '영상 정보';
  static const String actionLabel = '정보';
  static const String analysisTitle = '분석';
  static const String readFailedMessage = '영상 정보를 읽지 못했어요';

  static const String durationLabel = '길이';
  static const String resolutionLabel = '해상도';
  static const String framesPerSecondLabel = '프레임률';
  static const String fileSizeLabel = '파일 크기';
  static const String recordedAtLabel = '찍은 시각';
  static const String savedAtLabel = '저장한 시각';
  static const String methodLabel = '분석 방식';
  static const String outcomeLabel = '결과';
  static const String elapsedLabel = '걸린 시간';

  static const String unknownValue = '모름';

  static const ShotLibraryService _libraryService = ShotLibraryService();

  /// 칸 모서리 길이 > "0:24"
  static String formatTileDuration(ShotVideoInfo videoInfo) =>
      PlaybackTimeFormatter.formatWholeSeconds(videoInfo.duration);

  /// 영상 줄: 찍은 시각은 메타데이터에 있을 때만
  static List<ShotInfoRow> buildVideoRows(Shot shot, ShotVideoInfo videoInfo) {
    final DateTime? recordedAt = videoInfo.recordedAt;
    return <ShotInfoRow>[
      (label: durationLabel, value: formatTileDuration(videoInfo)),
      (label: resolutionLabel, value: _formatResolution(videoInfo)),
      (
        label: framesPerSecondLabel,
        value: videoInfo.framesPerSecond > 0
            ? '${videoInfo.framesPerSecond.round()}fps'
            : unknownValue,
      ),
      (
        label: fileSizeLabel,
        value: FileSizeLabelFormatter.format(videoInfo.fileBytes),
      ),
      if (recordedAt != null)
        (
          label: recordedAtLabel,
          value: _libraryService.formatDateTime(recordedAt),
        ),
      (
        label: savedAtLabel,
        value: _libraryService.formatDateTime(shot.createdAt),
      ),
    ];
  }

  /// 분석 줄 (분석 기록이 없으면 빈 목록): 방식·걸린 시간은 기록된 분석만, 방식 이름은 받은 변환으로 (못 바꾸면 줄 생략)
  static List<ShotInfoRow> buildAnalysisRows(
    ShotAnalysis? analysis, {
    required ShotAnalysisMethodLabeler toMethodLabel,
  }) {
    if (analysis == null) return const <ShotInfoRow>[];
    final String? methodKey = analysis.methodKey;
    final String? methodLabelValue = methodKey == null
        ? null
        : toMethodLabel(methodKey);
    final int? elapsedMilliseconds = analysis.elapsedMilliseconds;
    return <ShotInfoRow>[
      if (methodLabelValue != null)
        (label: methodLabel, value: methodLabelValue),
      (label: outcomeLabel, value: _formatOutcome(analysis)),
      if (elapsedMilliseconds != null)
        (
          label: elapsedLabel,
          value: DurationLabelFormatter.format(
            Duration(milliseconds: elapsedMilliseconds),
          ),
        ),
    ];
  }

  /// "1080 × 1920" (모르면 "모름")
  static String _formatResolution(ShotVideoInfo videoInfo) {
    if (videoInfo.widthPixels <= 0 || videoInfo.heightPixels <= 0) {
      return unknownValue;
    }
    return '${videoInfo.widthPixels} × ${videoInfo.heightPixels}';
  }

  /// "타구 2개 · 후보 1개" / "후보 3개" / "못 찾음" / "실패" / "분석 대기"
  static String _formatOutcome(ShotAnalysis analysis) {
    switch (analysis.status) {
      case ShotAnalysisStatus.pending:
        return analysis.isPausedByInterruptions
            ? ShotAnalysisStatusOverlay.pausedLabel
            : ShotAnalysisStatusOverlay.waitingSemanticLabel;
      case ShotAnalysisStatus.failed:
        return ShotAnalysisStatusOverlay.failedLabel;
      case ShotAnalysisStatus.finished:
        final List<String> counts = <String>[
          if (analysis.confirmedShotCount > 0)
            '타구 ${analysis.confirmedShotCount}개',
          if (analysis.possibleShotCount > 0)
            ShotAnalysisStatusOverlay.formatPossibleLabel(
              analysis.possibleShotCount,
            ),
        ];
        return counts.isEmpty
            ? ShotAnalysisStatusOverlay.notFoundLabel
            : counts.join(' · ');
    }
  }
}
