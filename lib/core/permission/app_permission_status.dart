/// 권한 상태 3개: granted 허용(쓸 수 있음), notRequested 아직 묻지 않음, denied 거절·제한(쓸 수 없음)
/// 사진 저장·알림(#152) 공통. 저장이 가능한 부분 허용은 granted로 둠
enum AppPermissionStatus {
  granted,
  notRequested,
  denied;

  bool get isGranted => this == AppPermissionStatus.granted;
}

/// 사진 저장 권한이 없어 갤러리에 저장하지 못함 (요청 거절, OS 제한, 저장 순간 OS 거부)
class PhotoSaveAccessDeniedException implements Exception {
  const PhotoSaveAccessDeniedException();

  @override
  String toString() => 'PhotoSaveAccessDeniedException';
}
