import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/core/config/mobile_platform.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_batch_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';

import '../data/app_store_update_source.dart';
import '../data/play_update_source.dart';
import '../data/release_documents.dart';
import '../domain/app_update_source.dart';

// 스토어에서 설치한 빌드의 installerStore (TestFlight·시뮬레이터·직접 설치는 다른 값)
const Set<String> _storeInstallers = <String>{
  'com.apple',
  'com.android.vending',
};

/// 이 기기의 스토어 (null: 확인하지 않는 플랫폼·빌드)
final appUpdateSourceProvider = Provider<AppUpdateSource?>((Ref ref) {
  // 디버그·테스트 빌드는 확인하지 않음 (개발자 도구 흉내로만 봄)
  if (!isMobilePlatform || kDebugMode || AppBuildFlavor.isTestBuild) {
    return null;
  }
  final ReleaseDocuments documents = ReleaseDocuments(
    preferences: ref.watch(appPreferenceStoreProvider),
  );
  return defaultTargetPlatform == TargetPlatform.iOS
      ? AppStoreUpdateSource(documents: documents)
      : PlayUpdateSource(documents: documents);
});

/// 설치 정보: 버전, 빌드 번호, 앱 식별자 (스토어 설치가 아니면 null)
final storeInstallProvider =
    FutureProvider<({String version, int? versionCode, String packageName})?>((
      Ref ref,
    ) async {
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      if (!_storeInstallers.contains(packageInfo.installerStore)) return null;
      return (
        version: packageInfo.version,
        versionCode: int.tryParse(packageInfo.buildNumber),
        packageName: packageInfo.packageName,
      );
    });

/// 업데이트 안내·재시작으로 끊기면 안 되는 일이 있는가: 가져오기, 분석, 영상 저장
final isAppBusyProvider = Provider<bool>(
  (Ref ref) =>
      ref.watch(videoImportProvider).isRunning ||
      ref.watch(analysisQueueProvider).any((job) => job.isActive) ||
      ref.watch(videoExportProvider).isBusy ||
      ref.watch(videoExportBatchProvider).isRunning,
);
