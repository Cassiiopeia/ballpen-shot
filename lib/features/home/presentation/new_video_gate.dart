import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/long_analysis_confirm.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';

/// 새 영상 열기 감싸기 (한 개): 남은 분석 수 확인 > 긴 영상이면 분석할지 확인 > 거절이면 임시 사본을 지우고 고르지 않은 것으로
Future<SwingVideoPickResult> Function() guardNewVideo(
  BuildContext context,
  WidgetRef ref,
  Future<SwingVideoPickResult> Function() openVideo,
) => () async {
  final SwingVideoPickResult pickResult = await openVideo();
  final VideoPlayerController? controller = pickResult.controller;
  if (controller == null || !context.mounted) return pickResult;
  // 한도 먼저 (분석할 수 없으면 길이를 묻지 않음, #845)
  if (await confirmNewVideo(context, ref, pickResult.sourceVideoPath) &&
      context.mounted &&
      await confirmLongAnalysis(context, ref, controller.value.duration)) {
    return pickResult;
  }
  await controller.dispose();
  await pickResult.releaseTemporaryVideos();
  return const SwingVideoPickResult.cancelled();
};
