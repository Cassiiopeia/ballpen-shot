import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/app_settings_opener.dart';
import 'package:ballpen_shot/core/permission/notification_access.dart';
import 'package:ballpen_shot/core/permission/photo_save_access.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

/// 권한 확인·설정 열기를 쓸 수 있는 플랫폼인지 (웹은 갤러리 저장·설정 화면 없음)
final isPermissionSettingsSupportedProvider = Provider<bool>(
  (Ref ref) => !kIsWeb,
);

final photoSaveAccessProvider = Provider<PhotoSaveAccess>(
  (Ref ref) => GalPhotoSaveAccess(
    preferenceStore: ref.watch(appPreferenceStoreProvider),
  ),
);

/// 사진 저장 권한 현재 상태 (설정 앱에서 돌아오면 invalidate로 다시 읽음)
final photoSaveAccessStatusProvider =
    FutureProvider.autoDispose<AppPermissionStatus>(
      (Ref ref) => ref.watch(photoSaveAccessProvider).readStatus(),
    );

final appSettingsOpenerProvider = Provider<AppSettingsOpener>(
  (Ref ref) => const PlatformAppSettingsOpener(),
);

final notificationAccessProvider = Provider<NotificationAccess>(
  (Ref ref) => PlatformNotificationAccess(
    preferenceStore: ref.watch(appPreferenceStoreProvider),
  ),
);

/// 알림 권한 현재 상태 (설정 앱에서 돌아오거나 요청한 뒤 invalidate로 다시 읽음, #152)
final notificationAccessStatusProvider =
    FutureProvider.autoDispose<AppPermissionStatus>(
      (Ref ref) => ref.watch(notificationAccessProvider).readStatus(),
    );
