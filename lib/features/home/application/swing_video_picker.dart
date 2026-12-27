import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart'
    show ImagePickerPlatform;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/library/application/shot_video_color_converter.dart';
import 'package:ballpen_shot/features/video_import/application/temporary_video_copies.dart';

/// 고른 영상 1개: 파일 이름, 기기 경로(웹·못 가져온 영상은 없음), 웹 재생 주소
typedef _PickedVideo = ({String name, String? path, Uri? webUri});

/// 스윙 영상 열기: 파일 선택(또는 저장된 영상 경로) > 한 개면 컨트롤러 생성 > initialize, 여러 개면 경로만 반환
class SwingVideoPicker {
  const SwingVideoPicker({
    this.videoColorConverter = const NativeShotVideoColorConverter(),
  });

  // HDR 영상을 열기 전에 SDR 사본으로 바꾸는 변환기 (편집 화면 표시·분석·저장이 같은 색을 보게)
  final ShotVideoColorConverter videoColorConverter;

  // 로그 접두사
  static const String _logTag = 'video pick';

  /// 열린 영상 정보 한 줄: 해상도, 길이
  static String _describeControllerSize(VideoPlayerController controller) {
    final VideoPlayerValue playerValue = controller.value;
    return 'size=${playerValue.size.width.round()}x${playerValue.size.height.round()}'
        ' duration=${(playerValue.duration.inMilliseconds / 1000).toStringAsFixed(1)}s';
  }

  /// 실패 시 만든 컨트롤러 dispose 후 failed 반환 (웹은 분석 대기열이 없어 한 개만 고름)
  /// onCopyStarted: 영상을 골라 기기로 복사하기 시작할 때 (여러 개면 시간이 걸려 가져오는 중 표시용)
  Future<SwingVideoPickResult> pickAndOpen({
    VoidCallback? onCopyStarted,
  }) async {
    VideoPlayerController? controller;
    // 한 개를 여는 동안 만든 임시 사본 (열지 못하면 삭제)
    final List<String> temporaryPaths = <String>[];
    try {
      final List<_PickedVideo> files = await _pickFiles(onCopyStarted);
      if (files.isEmpty) {
        AppLogger.info(_logTag, 'pick cancelled');
        return const SwingVideoPickResult.cancelled();
      }
      // 못 가져온 영상은 경로 없는 자리표시로 옴 (file_picker_darwin 포크, third_party)
      final List<_PickedVideo> loadedFiles = <_PickedVideo>[
        for (final _PickedVideo pickedFile in files)
          if (kIsWeb || pickedFile.path != null) pickedFile,
      ];
      final int skippedCount = files.length - loadedFiles.length;
      AppLogger.info(
        _logTag,
        'picked : count=${files.length} skipped=$skippedCount'
        '${loadedFiles.isEmpty ? '' : ' ${LogValueSanitizer.describeVideoFile(loadedFiles.first.name)}'}',
      );
      if (files.length > 1) {
        return SwingVideoPickResult.multiple(<String>[
          for (final _PickedVideo pickedFile in loadedFiles) pickedFile.path!,
        ], skippedCount: skippedCount);
      }
      final _PickedVideo file = loadedFiles.single;
      // 웹은 파일 경로가 없어 blob 주소로 재생
      if (!kIsWeb) temporaryPaths.add(file.path!);
      final String? playPath = kIsWeb
          ? null
          : await _toSdrCopyIfHdr(file.path!);
      if (playPath != null && playPath != file.path) {
        temporaryPaths.add(playPath);
      }
      controller = kIsWeb
          ? VideoPlayerController.networkUrl(file.webUri!)
          : VideoPlayerController.file(File(playPath!));
      await controller.initialize();
      AppLogger.info(
        _logTag,
        'opened : ${_describeControllerSize(controller)}',
      );
      return SwingVideoPickResult.opened(
        controller,
        sourceVideoPath: playPath,
        temporaryVideoPaths: <String>[?playPath, ?file.path],
      );
    } catch (error) {
      AppLogger.error(_logTag, 'pick open failed', error: error);
      await controller?.dispose();
      await _deleteTemporaryVideos(temporaryPaths);
      return const SwingVideoPickResult.failed();
    }
  }

  /// 영상 고르기 창: Android 는 시스템 사진 선택기(영상만), 그 외는 파일 선택 (웹은 한 개만)
  Future<List<_PickedVideo>> _pickFiles(VoidCallback? onCopyStarted) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return _pickFromAndroidPhotoPicker(onCopyStarted);
    }
    // pickFiles는 여러 개 선택, pickFile은 한 개 선택
    final List<PlatformFile> files = kIsWeb
        ? <PlatformFile>[?await FilePicker.pickFile(type: FileType.video)]
        : await FilePicker.pickFiles(
            type: FileType.video,
            onFileLoading: (FilePickerStatus status) {
              if (status == FilePickerStatus.picking) onCopyStarted?.call();
            },
          );
    return <_PickedVideo>[
      for (final PlatformFile file in files)
        (name: file.name, path: kIsWeb ? null : file.path, webUri: file.uri),
    ];
  }

  /// file_picker 의 문서 선택기는 삼성에서 파일 관리자 화면이라 사진 선택기를 씀
  Future<List<_PickedVideo>> _pickFromAndroidPhotoPicker(
    VoidCallback? onCopyStarted,
  ) async {
    final ImagePickerPlatform platform = ImagePickerPlatform.instance;
    if (platform is ImagePickerAndroid) platform.useAndroidPhotoPicker = true;
    // 복사 시작 알림이 없어, 선택기가 닫혀 앱이 돌아온 때를 시작으로 봄
    final AppLifecycleListener pickerClosedListener = AppLifecycleListener(
      onResume: () => onCopyStarted?.call(),
    );
    final List<XFile> videos;
    try {
      videos = await ImagePicker().pickMultiVideo();
    } finally {
      pickerClosedListener.dispose();
    }
    return <_PickedVideo>[
      for (final XFile video in videos)
        (name: video.name, path: video.path, webUri: null),
    ];
  }

  /// 다른 앱에서 받은 영상: 여러 개면 경로만, 한 개면 고른 영상과 같게 열기 (샷 저장 원본 경로 포함)
  Future<SwingVideoPickResult> openReceivedVideos(
    List<String> videoPaths,
  ) async {
    if (videoPaths.length > 1) return SwingVideoPickResult.multiple(videoPaths);
    final String playPath = await _toSdrCopyIfHdr(videoPaths.single);
    final SwingVideoPickResult openResult = await openVideoFile(playPath);
    final VideoPlayerController? controller = openResult.controller;
    final List<String> temporaryPaths = <String>{
      playPath,
      videoPaths.single,
    }.toList();
    if (controller == null) {
      await _deleteTemporaryVideos(temporaryPaths);
      return openResult;
    }
    return SwingVideoPickResult.opened(
      controller,
      sourceVideoPath: playPath,
      temporaryVideoPaths: temporaryPaths,
    );
  }

  /// 열지 못한 영상의 임시 사본 삭제 (임시 폴더 밖 원본은 대상 아님)
  Future<void> _deleteTemporaryVideos(List<String> videoPaths) async {
    const TemporaryVideoCopies temporaryCopies = TemporaryVideoCopies();
    for (final String path in videoPaths) {
      await temporaryCopies.delete(path);
    }
  }

  /// HDR 영상이면 임시 폴더에 SDR 사본을 만들어 그 경로, 아니거나 변환 실패면 받은 경로 그대로
  Future<String> _toSdrCopyIfHdr(String videoPath) async {
    final Directory temporaryDirectory = await getTemporaryDirectory();
    final String sdrCopyPath =
        '${temporaryDirectory.path}/${TemporaryVideoCopies.sdrCopyNamePrefix}'
        '${DateTime.now().microsecondsSinceEpoch}.mp4';
    final bool isConverted = await videoColorConverter.convertToSdr(
      sourcePath: videoPath,
      outputPath: sdrCopyPath,
    );
    return isConverted && await File(sdrCopyPath).exists()
        ? sdrCopyPath
        : videoPath;
  }

  /// 영상 가로 / 세로 비율 읽기: 잠깐 열어 크기만 확인 (열 수 없으면 null)
  Future<double?> readVideoAspectRatio(String videoFilePath) async {
    final SwingVideoPickResult pickResult = await openVideoFile(videoFilePath);
    final VideoPlayerController? controller = pickResult.controller;
    if (controller == null) return null;
    final double aspectRatio = controller.value.aspectRatio;
    await controller.dispose();
    return aspectRatio.isFinite && aspectRatio > 0 ? aspectRatio : null;
  }

  /// 영상 길이 읽기: 잠깐 열어 길이만 확인 (열 수 없으면 null)
  Future<Duration?> readVideoDuration(String videoFilePath) async {
    final SwingVideoPickResult pickResult = await openVideoFile(videoFilePath);
    final VideoPlayerController? controller = pickResult.controller;
    if (controller == null) return null;
    final Duration duration = controller.value.duration;
    await controller.dispose();
    return duration;
  }

  /// 영상 파일 경로로 열기: 저장된 샷의 사본, 분석이 끝난 대기열 영상 (파일이 없거나 열 수 없으면 failed)
  Future<SwingVideoPickResult> openVideoFile(String videoFilePath) async {
    VideoPlayerController? controller;
    try {
      controller = VideoPlayerController.file(File(videoFilePath));
      await controller.initialize();
      AppLogger.info(
        _logTag,
        'opened saved video : ${_describeControllerSize(controller)}',
      );
      return SwingVideoPickResult.opened(controller);
    } catch (error) {
      AppLogger.error(_logTag, 'saved video open failed', error: error);
      await controller?.dispose();
      return const SwingVideoPickResult.failed();
    }
  }
}
