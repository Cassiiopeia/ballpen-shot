import 'package:in_app_update/in_app_update.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';

import '../domain/app_update_offer.dart';
import '../domain/app_update_source.dart';
import 'release_documents.dart';

const String _logTag = 'app update';

// 새 소식이 한국어로만 있어 다른 언어는 이유 줄 없음
const String _changelogLanguage = 'ko';

/// Play 앱 내 업데이트 (유연한 방식: 받는 동안 앱을 계속 씀, 설치는 사용자가 누를 때)
/// Play 밖 설치 빌드는 확인이 실패하는 것이 정상
class PlayUpdateSource implements AppUpdateSource {
  const PlayUpdateSource({required this.documents});

  final ReleaseDocuments documents;

  @override
  Future<AppUpdateOffer?> findOffer(AppUpdateQuery query) async {
    try {
      final AppUpdateInfo playUpdate = await InAppUpdate.checkForUpdate();
      // 받다 만 판(developerTriggered)도 이어서 안내
      final bool isAvailable =
          playUpdate.updateAvailability == UpdateAvailability.updateAvailable ||
          playUpdate.updateAvailability ==
              UpdateAvailability.developerTriggeredUpdateInProgress;
      if (!isAvailable) return null;
      return AppUpdateOffer(
        versionLabel: 'build-${playUpdate.availableVersionCode}',
        storePage: Uri.https(
          'play.google.com',
          '/store/apps/details',
          <String, String>{'id': query.packageName},
        ),
        reasons: query.languageCode == _changelogLanguage
            ? await documents.readReasons(query.installedVersion)
            : const <String>[],
        isRequired: await documents.isRequired(
          (policy) => policy.isRequiredForVersionCode(
            installedCode: query.installedVersionCode,
            storeCode: playUpdate.availableVersionCode,
          ),
        ),
      );
    } catch (error) {
      AppLogger.info(_logTag, 'play check skipped : $error');
      return null;
    }
  }

  @override
  Future<AppUpdateDownload> download() async {
    try {
      return switch (await InAppUpdate.startFlexibleUpdate()) {
        AppUpdateResult.success => AppUpdateDownload.downloaded,
        AppUpdateResult.userDeniedUpdate => AppUpdateDownload.declined,
        AppUpdateResult.inAppUpdateFailed => AppUpdateDownload.unavailable,
      };
    } catch (error) {
      AppLogger.warning(_logTag, 'play download failed', error: error);
      return AppUpdateDownload.unavailable;
    }
  }

  @override
  Future<void> install() async {
    try {
      await InAppUpdate.completeFlexibleUpdate();
    } catch (error) {
      AppLogger.warning(_logTag, 'play install failed', error: error);
    }
  }
}
