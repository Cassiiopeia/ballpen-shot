import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/long_analysis_confirm.dart';
import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/presentation/pages/editor_page.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';

/// 저장된 등급을 읽은 뒤의 '고르면 바로 분석' 여부
Future<bool> _readCanAutoStart(WidgetRef ref) async {
  await ref.read(featureAccessProvider.notifier).restored;
  return ref.read(featureAccessProvider).canAutoStartAnalysis;
}

/// 새 영상 열기 감싸기 (한 개): 긴 영상이면 전체·구간 확인 > 거절이면 임시 사본을 지우고 고르지 않은 것으로
Future<SwingVideoPickResult> Function() guardNewVideo(
  BuildContext context,
  WidgetRef ref,
  Future<SwingVideoPickResult> Function() openVideo,
) => () async {
  final SwingVideoPickResult pickResult = await openVideo();
  final VideoPlayerController? controller = pickResult.controller;
  if (controller == null || !context.mounted) return pickResult;
  final bool isAutoStart = await _readCanAutoStart(ref);
  if (context.mounted) {
    try {
      final SwingVideoPickResult? confirmed = await _confirmAnalysisScope(
        context,
        ref,
        pickResult,
        isAnalysisStarting: isAutoStart,
      );
      if (confirmed != null) return confirmed;
    } catch (error) {
      // 구간을 고를 영상을 다시 열지 못함: 열기 실패 안내
      AppLogger.warning(
        'video import',
        'range choice open failed : '
            'reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      await controller.dispose();
      await pickResult.releaseTemporaryVideos();
      return const SwingVideoPickResult.failed();
    }
  }
  await controller.dispose();
  await pickResult.releaseTemporaryVideos();
  return const SwingVideoPickResult.cancelled();
};

/// 긴 영상 확인 > 분석할 결과 (전체 또는 고른 구간, 취소면 null). 구간 화면에서 뒤로 가면 다시 물음
Future<SwingVideoPickResult?> _confirmAnalysisScope(
  BuildContext context,
  WidgetRef ref,
  SwingVideoPickResult pickResult, {
  required bool isAnalysisStarting,
}) async {
  final Duration videoDuration = pickResult.controller!.value.duration;
  final String? videoPath = pickResult.sourceVideoPath;
  while (true) {
    if (!context.mounted) return null;
    final LongAnalysisChoice choice = await confirmLongAnalysis(
      context,
      ref,
      videoDuration,
      // 구간은 샷을 만드는 환경에서만 (파일 경로가 있어야 다시 열 수 있음)
      canTrim: videoPath != null,
      isAnalysisStarting: isAnalysisStarting,
    );
    switch (choice) {
      case LongAnalysisChoice.analyze:
        return pickResult;
      case LongAnalysisChoice.cancel:
        return null;
      case LongAnalysisChoice.trim:
        if (!context.mounted) return null;
        final AnalysisRange? range = await chooseAnalysisRange(
          context,
          ref,
          videoPath!,
        );
        if (range == null) continue;
        // 전체를 고르면 구간 없음
        final bool isWholeVideo =
            range.start == Duration.zero && range.end >= videoDuration;
        return pickResult.withAnalysisRange(isWholeVideo ? null : range);
    }
  }
}

/// 새 영상 여러 개: 바로 분석하는 등급만 합친 길이가 길면 한 번 확인 > 가져올 영상 (거절이면 임시 사본을 지우고 빈 목록)
Future<List<String>> confirmNewVideoBatch(
  BuildContext context,
  WidgetRef ref,
  List<String> videoPaths, {
  required Future<Duration?> Function(String videoFilePath) readVideoDuration,
}) async {
  if (!await _readCanAutoStart(ref)) return videoPaths;
  // 길이를 못 읽은 영상은 합계에서 뺌
  Duration totalDuration = Duration.zero;
  for (final String path in videoPaths) {
    totalDuration += await readVideoDuration(path) ?? Duration.zero;
  }
  if (context.mounted &&
      await confirmLongAnalysis(
            context,
            ref,
            totalDuration,
            videoCount: videoPaths.length,
          ) ==
          LongAnalysisChoice.analyze) {
    return videoPaths;
  }
  await deleteUnanalyzedVideos(videoPaths);
  return const <String>[];
}

/// 편집 화면의 가위로 분석할 구간 고르기 (편집 화면이 컨트롤러를 닫으므로 따로 만듦) > 닫으면 null
Future<AnalysisRange?> chooseAnalysisRange(
  BuildContext context,
  WidgetRef ref,
  String videoPath,
) async {
  final VideoPlayerController rangeController = VideoPlayerController.file(
    File(videoPath),
  );
  try {
    await rangeController.initialize();
  } catch (_) {
    await rangeController.dispose();
    rethrow;
  }
  if (!context.mounted) {
    await rangeController.dispose();
    return null;
  }
  ref
      .read(editorSessionProvider.notifier)
      .open(EditorSession.analysisRangeChoice(videoPath));
  return Navigator.of(context).push(
    BsFadeScaleRoute<AnalysisRange>(
      canSwipeBack: false,
      builder: (_) => EditorPage(
        controller: rangeController,
        describeRangeEstimate: (Duration rangeDuration) =>
            describeRangeEstimate(context, ref, rangeDuration),
      ),
    ),
  );
}
