import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';

/// 스윙 영상 열기: 파일 선택(또는 저장된 영상 경로) > 한 개면 컨트롤러 생성 > initialize, 여러 개면 경로만 반환
class SwingVideoPicker {
  const SwingVideoPicker();

  /// 실패 시 만든 컨트롤러 dispose 후 failed 반환 (웹은 분석 대기열이 없어 한 개만 고름)
  Future<SwingVideoPickResult> pickAndOpen() async {
    VideoPlayerController? controller;
    try {
      // pickFiles는 여러 개 선택, pickFile은 한 개 선택
      final List<PlatformFile> files = kIsWeb
          ? <PlatformFile>[?await FilePicker.pickFile(type: FileType.video)]
          : await FilePicker.pickFiles(type: FileType.video);
      if (files.isEmpty) return const SwingVideoPickResult.cancelled();
      final PlatformFile file = files.first;
      if (files.length > 1) {
        return SwingVideoPickResult.multiple(<String>[
          for (final PlatformFile pickedFile in files)
            if (pickedFile.path != null) pickedFile.path!,
        ]);
      }
      // 웹은 파일 경로가 없어 blob 주소로 재생
      controller = kIsWeb
          ? VideoPlayerController.networkUrl(file.uri)
          : VideoPlayerController.file(File(file.path!));
      await controller.initialize();
      return SwingVideoPickResult.opened(
        controller,
        sourceVideoPath: kIsWeb ? null : file.path,
      );
    } catch (_) {
      await controller?.dispose();
      return const SwingVideoPickResult.failed();
    }
  }

  /// 영상 파일 경로로 열기: 저장된 샷의 사본, 분석이 끝난 대기열 영상 (파일이 없거나 열 수 없으면 failed)
  Future<SwingVideoPickResult> openVideoFile(String videoFilePath) async {
    VideoPlayerController? controller;
    try {
      controller = VideoPlayerController.file(File(videoFilePath));
      await controller.initialize();
      return SwingVideoPickResult.opened(controller);
    } catch (_) {
      await controller?.dispose();
      return const SwingVideoPickResult.failed();
    }
  }
}
