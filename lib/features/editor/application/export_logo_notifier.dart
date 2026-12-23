import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/export_logo.dart';

final exportLogoProvider = NotifierProvider<ExportLogoNotifier, ExportLogo>(
  ExportLogoNotifier.new,
);

/// 내 로고 설정: 그림 고르기 > 앱 안에 복사 > 위치·켜짐 저장
class ExportLogoNotifier extends Notifier<ExportLogo> {
  // preferences.json 키: 로고 파일 이름(앱 폴더 경로는 설치마다 바뀌어 이름만 저장), 위치, 켜짐
  static const String fileNamePreferenceKey = 'exportLogoFileName';
  static const String cornerPreferenceKey = 'exportLogoCorner';
  static const String isOnPreferenceKey = 'isExportLogoOn';
  static const String _directoryName = 'export_logo';
  // 저장 영상에 넉넉한 로고 최대 변 (화소)
  static const double _maximumSidePixels = 1024;

  @override
  ExportLogo build() {
    _restore();
    return const ExportLogo();
  }

  Future<Directory> _directory() async => Directory(
    '${(await getApplicationSupportDirectory()).path}/$_directoryName',
  );

  Future<void> _restore() async {
    try {
      final store = ref.read(appPreferenceStoreProvider);
      final String? fileName = await store.readString(fileNamePreferenceKey);
      final String? cornerName = await store.readString(cornerPreferenceKey);
      final bool isOn = await store.readBool(isOnPreferenceKey) ?? false;
      final File? file = fileName == null || fileName.isEmpty
          ? null
          : File('${(await _directory()).path}/$fileName');
      if (!ref.mounted) return;
      state = ExportLogo(
        imagePath: file != null && file.existsSync() ? file.path : null,
        corner: ExportLogoCorner.values.firstWhere(
          (ExportLogoCorner corner) => corner.name == cornerName,
          orElse: () => ExportLogoCorner.topRight,
        ),
        isOn: isOn,
      );
    } catch (error) {
      _warn('load', error);
    }
  }

  /// 갤러리에서 로고 고르기. 고르면 켜짐. 취소·실패면 false
  Future<bool> pickImage() async {
    try {
      final XFile? picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: _maximumSidePixels,
        maxHeight: _maximumSidePixels,
      );
      if (picked == null) return false;
      final Directory directory = await _directory();
      await directory.create(recursive: true);
      // 그림 캐시가 남지 않게 이름은 매번 새로
      final String fileName = 'logo_${DateTime.now().microsecondsSinceEpoch}';
      final File file = File('${directory.path}/$fileName');
      // 새 로고 쓰기 > 이름 저장 > 옛 로고 삭제 (중간에 실패하면 옛 로고 유지)
      try {
        await file.writeAsBytes(await picked.readAsBytes(), flush: true);
        await ref
            .read(appPreferenceStoreProvider)
            .writeString(fileNamePreferenceKey, fileName);
      } catch (_) {
        if (await file.exists()) await file.delete();
        rethrow;
      }
      if (!ref.mounted) return false;
      state = state.copyWith(imagePath: file.path, isOn: true);
      await ref
          .read(appPreferenceStoreProvider)
          .writeBool(isOnPreferenceKey, isEnabled: true);
      await _deleteOtherFiles(directory, fileName);
      return true;
    } catch (error) {
      _warn('pick', error);
      return false;
    }
  }

  /// 지금 쓰는 로고 말고 남은 파일 삭제 (실패 무시)
  Future<void> _deleteOtherFiles(Directory directory, String fileName) async {
    try {
      await for (final FileSystemEntity entry in directory.list()) {
        if (entry is File && entry.uri.pathSegments.last != fileName) {
          await entry.delete();
        }
      }
    } on FileSystemException catch (error) {
      _warn('cleanup', error);
    }
  }

  Future<void> selectCorner(ExportLogoCorner corner) async {
    state = state.copyWith(corner: corner);
    await _write(
      () => ref
          .read(appPreferenceStoreProvider)
          .writeString(cornerPreferenceKey, corner.name),
    );
  }

  Future<void> setOn({required bool isOn}) async {
    state = state.copyWith(isOn: isOn);
    await _write(
      () => ref
          .read(appPreferenceStoreProvider)
          .writeBool(isOnPreferenceKey, isEnabled: isOn),
    );
  }

  Future<void> _write(Future<void> Function() write) async {
    try {
      await write();
    } catch (error) {
      _warn('save', error);
    }
  }

  void _warn(String action, Object error) => AppLogger.warning(
    'export logo',
    '$action failed : reason=${FailureReasonClassifier.classify(error).name}',
    error: error,
  );
}
