import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/features/analysis_queue/presentation/long_analysis_confirm.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';

/// 영상 열기 감싸기: 긴 영상 한 개면 분석할지 확인 > 취소면 임시 사본을 지우고 고르지 않은 것으로
Future<SwingVideoPickResult> Function() guardLongVideo(
  BuildContext context,
  WidgetRef ref,
  Future<SwingVideoPickResult> Function() openVideo,
) => () async {
  final SwingVideoPickResult pickResult = await openVideo();
  final VideoPlayerController? controller = pickResult.controller;
  if (controller == null || !context.mounted) return pickResult;
  if (await confirmLongAnalysis(context, ref, controller.value.duration)) {
    return pickResult;
  }
  await controller.dispose();
  await pickResult.releaseTemporaryVideos();
  return const SwingVideoPickResult.cancelled();
};
