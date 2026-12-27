import 'package:ballpen_shot/core/format/duration_label_formatter.dart';
import 'package:ballpen_shot/core/format/file_size_label_formatter.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_method_labeler.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';
import 'package:ballpen_shot/features/library/presentation/shot_date_labels.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 정보 보기 한 줄: 이름 · 값
typedef ShotInfoRow = ({String label, String value});

/// 영상 정보 보기 문구: 칸 길이 표시, 영상 줄(길이·해상도·프레임률·크기·시각), 분석 줄(방식·결과·걸린 시간)
abstract final class ShotVideoInfoTexts {
  /// 칸 모서리 길이 > "0:24"
  static String formatTileDuration(Duration duration) =>
      PlaybackTimeFormatter.formatWholeSeconds(duration);

  /// 영상 줄: 찍은 시각은 메타데이터에 있을 때만
  static List<ShotInfoRow> buildVideoRows(
    AppLocalizations texts,
    Shot shot,
    ShotVideoInfo videoInfo,
  ) {
    final DateTime? recordedAt = videoInfo.recordedAt;
    return <ShotInfoRow>[
      (
        label: texts.libraryInfoDuration,
        value: formatTileDuration(videoInfo.duration),
      ),
      (
        label: texts.libraryInfoResolution,
        value: _formatResolution(texts, videoInfo),
      ),
      (
        label: texts.libraryInfoFrameRate,
        value: videoInfo.framesPerSecond > 0
            ? '${videoInfo.framesPerSecond.round()}fps'
            : texts.libraryInfoUnknown,
      ),
      (
        label: texts.libraryInfoFileSize,
        value: FileSizeLabelFormatter.format(videoInfo.fileBytes),
      ),
      if (recordedAt != null)
        (
          label: texts.libraryInfoRecordedAt,
          value: ShotDateLabels.formatDateTime(texts, recordedAt),
        ),
      (
        label: texts.libraryInfoSavedAt,
        value: ShotDateLabels.formatDateTime(texts, shot.createdAt),
      ),
    ];
  }

  /// 분석 줄 (분석 기록이 없으면 빈 목록): 방식·걸린 시간은 기록된 분석만, 방식 이름은 받은 변환으로 (못 바꾸면 줄 생략)
  static List<ShotInfoRow> buildAnalysisRows(
    AppLocalizations texts,
    ShotAnalysis? analysis, {
    required bool hasDrawnLine,
    required ShotAnalysisMethodLabeler toMethodLabel,
  }) {
    if (analysis == null) return const <ShotInfoRow>[];
    final String? methodKey = analysis.methodKey;
    final String? methodLabelValue = methodKey == null
        ? null
        : toMethodLabel(texts, methodKey);
    final int? elapsedMilliseconds = analysis.elapsedMilliseconds;
    return <ShotInfoRow>[
      if (methodLabelValue != null)
        (label: texts.libraryInfoMethod, value: methodLabelValue),
      // 직접 그린 선이 있으면 '못 찾음' 줄은 뺌
      if (!(hasDrawnLine && _hasFoundNothing(analysis)))
        (
          label: texts.libraryInfoOutcome,
          value: _formatOutcome(texts, analysis),
        ),
      if (elapsedMilliseconds != null)
        (
          label: texts.libraryInfoElapsed,
          value: DurationLabelFormatter.format(
            texts,
            Duration(milliseconds: elapsedMilliseconds),
          ),
        ),
    ];
  }

  /// "1080 × 1920" (모르면 "모름")
  static String _formatResolution(
    AppLocalizations texts,
    ShotVideoInfo videoInfo,
  ) {
    if (videoInfo.widthPixels <= 0 || videoInfo.heightPixels <= 0) {
      return texts.libraryInfoUnknown;
    }
    return '${videoInfo.widthPixels} × ${videoInfo.heightPixels}';
  }

  /// 분석은 끝났고 타구도 후보도 없음
  static bool _hasFoundNothing(ShotAnalysis analysis) =>
      analysis.status == ShotAnalysisStatus.finished &&
      analysis.confirmedShotCount == 0 &&
      analysis.possibleShotCount == 0;

  /// "타구 2개 · 후보 1개" / "후보 3개" / "못 찾음" / "실패" / "분석 대기"
  static String _formatOutcome(AppLocalizations texts, ShotAnalysis analysis) {
    switch (analysis.status) {
      case ShotAnalysisStatus.pending:
        return analysis.isPausedByInterruptions
            ? texts.libraryBadgePaused
            : texts.analysisStatusWaiting;
      case ShotAnalysisStatus.failed:
        return texts.libraryBadgeFailed;
      case ShotAnalysisStatus.finished:
        final List<String> counts = <String>[
          if (analysis.confirmedShotCount > 0)
            texts.analysisStatusShotCount(analysis.confirmedShotCount),
          if (analysis.possibleShotCount > 0)
            texts.analysisStatusPossibleCount(analysis.possibleShotCount),
        ];
        return counts.isEmpty
            ? texts.analysisStatusNotFound
            : counts.join(' · ');
    }
  }
}
