import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';

/// 예상 분석 시간이 이보다 길면 시작 전에 물음
const Duration longAnalysisThreshold = Duration(minutes: 10);

/// 긴 영상이면 분석할지 확인 > 진행해도 되면 true (짧거나 근거가 없으면 묻지 않음)
/// 여러 개면 videoDuration 은 합계, videoCount 는 영상 수
Future<bool> confirmLongAnalysis(
  BuildContext context,
  WidgetRef ref,
  Duration videoDuration, {
  int videoCount = 1,
}) async {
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
  final double? warningSeconds = AnalysisDurationEstimator.toWarningSeconds(
    methodSettings: settings,
    videoDurationSeconds: videoDurationSeconds,
    estimate: estimate,
  );
  if (warningSeconds == null ||
      warningSeconds < longAnalysisThreshold.inSeconds) {
    return true;
  }
  return _showConfirm(context, estimate, videoCount);
}

/// 확인 창 (시간은 이 휴대폰 기록이 있을 때만 말함) > 분석하면 true
Future<bool> _showConfirm(
  BuildContext context,
  AnalysisDurationEstimate? estimate,
  int videoCount,
) {
  final AppLocalizations texts = AppLocalizations.of(context);
  final bool isMeasured = estimate?.isMeasuredOnDevice ?? false;
  final int totalMinutes =
      ((estimate?.seconds ?? 0) / Duration.secondsPerMinute).round();
  final int hours = totalMinutes ~/ Duration.minutesPerHour;
  final int minutes = totalMinutes % Duration.minutesPerHour;
  return showBsConfirmDialog(
    context: context,
    title: videoCount > 1
        ? texts.longVideosTitle(videoCount)
        : texts.longVideoTitle,
    message: !isMeasured
        ? texts.longVideoUnmeasured
        : hours > 0
        ? texts.longVideoHours(hours, minutes)
        : texts.longVideoMinutes(minutes),
    confirmLabel: texts.longVideoAnalyze,
    cancelLabel: texts.commonCancel,
  );
}
