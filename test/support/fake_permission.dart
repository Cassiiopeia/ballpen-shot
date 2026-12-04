import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/app_settings_opener.dart';
import 'package:ballpen_shot/core/permission/notification_access.dart';
import 'package:ballpen_shot/core/permission/photo_save_access.dart';

/// 가짜 사진 저장 권한: 읽기 상태와 요청 결과를 시험에서 정함
class FakePhotoSaveAccess implements PhotoSaveAccess {
  FakePhotoSaveAccess({
    this.status = AppPermissionStatus.granted,
    AppPermissionStatus? statusAfterRequest,
  }) : statusAfterRequest = statusAfterRequest ?? status;

  AppPermissionStatus status;
  AppPermissionStatus statusAfterRequest;
  int requestCount = 0;

  @override
  Future<AppPermissionStatus> readStatus() async => status;

  @override
  Future<AppPermissionStatus> request() async {
    requestCount++;
    status = statusAfterRequest;
    return status;
  }
}

/// 설정 열기 호출 수만 세는 가짜
class FakeAppSettingsOpener implements AppSettingsOpener {
  int openCount = 0;

  @override
  Future<void> open() async => openCount++;
}

/// 가짜 알림 권한: 읽기 상태와 요청 결과를 시험에서 정함
class FakeNotificationAccess implements NotificationAccess {
  FakeNotificationAccess({
    this.status = AppPermissionStatus.notRequested,
    this.statusAfterRequest = AppPermissionStatus.granted,
  });

  AppPermissionStatus status;
  AppPermissionStatus statusAfterRequest;
  int requestCount = 0;

  @override
  Future<AppPermissionStatus> readStatus() async => status;

  @override
  Future<AppPermissionStatus> request() async {
    requestCount++;
    status = statusAfterRequest;
    return status;
  }
}
