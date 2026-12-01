import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';

/// 스윙 영상 열기: 파일 선택 > 컨트롤러 생성 > initialize
class SwingVideoPicker {
  const SwingVideoPicker();

  /// 실패 시 만든 컨트롤러 dispose 후 failed 반환
  Future<SwingVideoPickResult> pickAndOpen() async {
    VideoPlayerController? controller;
    try {
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.video,
      );
      if (file == null) return const SwingVideoPickResult.cancelled();
      // 웹은 파일 경로가 없어 blob 주소로 재생
      controller = kIsWeb
          ? VideoPlayerController.networkUrl(file.uri)
          : VideoPlayerController.file(File(file.path!));
      await controller.initialize();
      return SwingVideoPickResult.opened(controller);
    } catch (_) {
      await controller?.dispose();
      return const SwingVideoPickResult.failed();
    }
  }
}
