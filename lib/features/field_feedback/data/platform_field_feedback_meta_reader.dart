import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pro_video_editor/pro_video_editor.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_meta_reader.dart';

/// 세션 시작 정보 읽기: dart:io(OS·코어 수) + 기기 상태 채널(모델·남은 메모리·배터리·발열) + 앱 정보 + 영상 메타데이터
/// 하나라도 실패하면 그 값만 빼고 계속 (분석·전송을 막지 않음)
class PlatformFieldFeedbackMetaReader implements FieldFeedbackMetaReader {
  const PlatformFieldFeedbackMetaReader({
    required this.commitSha,
    required this.flavorName,
  });

  // 빌드 커밋 (테스트 빌드 워크플로가 주입, 없으면 빈 값)
  final String commitSha;
  // 빌드 종류 이름: debug, test, release
  final String flavorName;

  static const MethodChannel _deviceStatusChannel = MethodChannel(
    NativeChannelNames.deviceStatus,
  );
  static const String _readDeviceStatusMethod = 'readDeviceStatus';
  static const int _bytesPerMegabyte = 1024 * 1024;

  @override
  Future<Map<String, Object?>> readDevice() async {
    final Map<String, Object?> nativeStatus = await _readNativeStatus();
    return <String, Object?>{
      'os': Platform.operatingSystem,
      'osVersion': Platform.operatingSystemVersion,
      'cpuCores': Platform.numberOfProcessors,
      'locale': Platform.localeName,
      'appMemoryMb': ProcessInfo.currentRss ~/ _bytesPerMegabyte,
      ...nativeStatus,
    };
  }

  @override
  Future<Map<String, Object?>> readApp() async {
    try {
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      return <String, Object?>{
        'version': packageInfo.version,
        'buildNumber': packageInfo.buildNumber,
        'commit': commitSha,
        'flavor': flavorName,
      };
    } catch (_) {
      return <String, Object?>{'commit': commitSha, 'flavor': flavorName};
    }
  }

  @override
  Future<Map<String, Object?>> readVideo(String videoPath) async {
    final File videoFile = File(videoPath);
    final Map<String, Object?> fileMeta = <String, Object?>{
      'fileName': videoFile.uri.pathSegments.last,
      'codec': videoFile.uri.pathSegments.last.split('.').last.toLowerCase(),
    };
    try {
      final VideoMetadata metadata = await ProVideoEditor.instance.getMetadata(
        EditorVideo.file(videoPath),
      );
      return <String, Object?>{
        ...fileMeta,
        'durationMs': metadata.duration.inMilliseconds,
        'width': metadata.resolution.width.round(),
        'height': metadata.resolution.height.round(),
        'fps': metadata.frameRate,
        'sizeBytes': metadata.fileSize,
        'rotation': metadata.rotation,
        'bitrate': metadata.bitrate,
        'hasAudio': metadata.audioDuration != null,
      };
    } catch (_) {
      return <String, Object?>{
        ...fileMeta,
        'sizeBytes': await _lengthOrNull(videoFile),
      };
    }
  }

  /// 기기 상태 채널 (모델, freeMemoryMb, batteryPercent, thermalState), 실패하면 빈 값
  static Future<Map<String, Object?>> _readNativeStatus() async {
    try {
      final Map<Object?, Object?>? status = await _deviceStatusChannel
          .invokeMapMethod<Object?, Object?>(_readDeviceStatusMethod);
      return <String, Object?>{
        for (final MapEntry<Object?, Object?> entry
            in (status ?? const <Object?, Object?>{}).entries)
          if (entry.key is String) entry.key! as String: entry.value,
      };
    } catch (_) {
      return const <String, Object?>{};
    }
  }

  static Future<int?> _lengthOrNull(File file) async {
    try {
      return await file.length();
    } catch (_) {
      return null;
    }
  }
}
