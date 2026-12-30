import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';

/// 예상 분석 시간이 이보다 길면 시작 전에 물음
const Duration longAnalysisThreshold = Duration(minutes: 10);

/// 긴 영상 확인 결과: analyze 전체 분석, trim 구간을 고르러 감, cancel 분석하지 않음
enum LongAnalysisChoice { analyze, trim, cancel }

/// 긴 영상이면 분석할지 확인 (짧거나 근거가 없으면 묻지 않고 analyze)
/// 여러 개면 videoDuration 은 합계, videoCount 는 영상 수. 구간 고르기는 canTrim 일 때만
/// isAnalysisStarting false: 넣기만 하는 등급이라 버튼이 '분석' 대신 '전체 넣기'
Future<LongAnalysisChoice> confirmLongAnalysis(
  BuildContext context,
  WidgetRef ref,
  Duration videoDuration, {
  int videoCount = 1,
  bool canTrim = false,
  bool isAnalysisStarting = true,
}) async {
  final (AnalysisDurationEstimate? estimate, double? warningSeconds) =
      _estimate(ref, videoDuration);
  if (warningSeconds == null ||
      warningSeconds < longAnalysisThreshold.inSeconds) {
    return LongAnalysisChoice.analyze;
  }
  return _showConfirm(
    context,
    estimate,
    videoCount,
    canTrim: canTrim,
    isAnalysisStarting: isAnalysisStarting,
  );
}

/// 예상 시간과 확인 판단용 초
(AnalysisDurationEstimate?, double?) _estimate(
  WidgetRef ref,
  Duration videoDuration,
) {
  final AnalysisMethodSettings settings = ref.read(
    analysisMethodSettingsProvider,
  );
  final double videoDurationSeconds =
      videoDuration.inMilliseconds / Duration.millisecondsPerSecond;
  final AnalysisDurationEstimate? estimate = AnalysisDurationEstimator.estimate(
    methodSettings: settings,
    videoDurationSeconds: videoDurationSeconds,
    recordedSecondsPerVideoSecond:
        ref.read(analysisSpeedRecordProvider)[settings.resultKey] ??
        const <double>[],
  );
  return (
    estimate,
    AnalysisDurationEstimator.toWarningSeconds(
      methodSettings: settings,
      videoDurationSeconds: videoDurationSeconds,
      estimate: estimate,
    ),
  );
}

/// 고른 구간의 예상 시간 한 줄 (이 휴대폰 기록이 없으면 null)
String? describeRangeEstimate(
  BuildContext context,
  WidgetRef ref,
  Duration rangeDuration,
) {
  final AnalysisDurationEstimate? estimate = _estimate(ref, rangeDuration).$1;
  if (estimate == null || !estimate.isMeasuredOnDevice) return null;
  final AppLocalizations texts = AppLocalizations.of(context);
  return texts.analysisRangeEstimate(
    AnalysisMethodLabels.formatEstimateLength(texts, estimate),
  );
}

/// 확인 창 (시간은 이 휴대폰 기록이 있을 때만 말함)
Future<LongAnalysisChoice> _showConfirm(
  BuildContext context,
  AnalysisDurationEstimate? estimate,
  int videoCount, {
  required bool canTrim,
  required bool isAnalysisStarting,
}) async {
  final AppLocalizations texts = AppLocalizations.of(context);
  final String title = videoCount > 1
      ? texts.longVideosTitle(videoCount)
      : texts.longVideoTitle;
  final String message = estimate == null || !estimate.isMeasuredOnDevice
      ? texts.longVideoUnmeasured
      : texts.longVideoEstimate(
          AnalysisMethodLabels.formatEstimateLength(texts, estimate),
        );
  if (!canTrim) {
    return await showBsConfirmDialog(
          context: context,
          title: title,
          message: message,
          confirmLabel: isAnalysisStarting
              ? texts.longVideoAnalyze
              : texts.longVideoKeepAll,
          cancelLabel: texts.commonCancel,
        )
        ? LongAnalysisChoice.analyze
        : LongAnalysisChoice.cancel;
  }
  return switch (await showBsStackedChoiceDialog(
    context: context,
    title: title,
    message: message,
    primaryLabel: texts.longVideoTrim,
    secondaryLabel: isAnalysisStarting
        ? texts.longVideoAnalyzeAll
        : texts.longVideoKeepAll,
    cancelLabel: texts.commonCancel,
  )) {
    BsStackedChoice.primary => LongAnalysisChoice.trim,
    BsStackedChoice.secondary => LongAnalysisChoice.analyze,
    BsStackedChoice.cancel => LongAnalysisChoice.cancel,
  };
}
