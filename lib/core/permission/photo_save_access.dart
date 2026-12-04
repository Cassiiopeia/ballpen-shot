import 'package:gal/gal.dart';

import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';

/// 사진 저장 권한: 상태 읽기(묻지 않음), 요청(처음이면 OS 요청 창)
abstract interface class PhotoSaveAccess {
  Future<AppPermissionStatus> readStatus();

  /// 이미 허용이면 창 없이 granted, 이미 거절했으면 OS가 창 없이 denied
  Future<AppPermissionStatus> request();
}

/// gal 기반 사진 저장 권한 (iOS 사진 추가 전용 권한, Android 9 이하 저장공간 권한)
/// Android 10 이상은 권한 없이 저장 가능해 항상 granted (gal hasAccess)
/// 아직 묻지 않음과 거절은 OS가 구분해 주지 않아 요청 기록으로 나눔
class GalPhotoSaveAccess implements PhotoSaveAccess {
  GalPhotoSaveAccess({required AppPreferenceStore preferenceStore})
    : _preferenceStore = preferenceStore;

  // preferences.json: 사진 저장 권한을 한 번이라도 요청했는지 (true 요청함)
  static const String hasRequestedPreferenceKey = 'hasRequestedPhotoSaveAccess';

  final AppPreferenceStore _preferenceStore;

  @override
  Future<AppPermissionStatus> readStatus() async {
    if (await Gal.hasAccess()) return AppPermissionStatus.granted;
    final bool hasRequested =
        await _preferenceStore.readBool(hasRequestedPreferenceKey) ?? false;
    return hasRequested
        ? AppPermissionStatus.denied
        : AppPermissionStatus.notRequested;
  }

  @override
  Future<AppPermissionStatus> request() async {
    if (await Gal.hasAccess()) return AppPermissionStatus.granted;
    final bool isGranted = await Gal.requestAccess();
    await _preferenceStore.writeBool(
      hasRequestedPreferenceKey,
      isEnabled: true,
    );
    return isGranted ? AppPermissionStatus.granted : AppPermissionStatus.denied;
  }
}
