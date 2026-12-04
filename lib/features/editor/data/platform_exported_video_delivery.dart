import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';

/// 내보낸 영상 전달: gal로 사진 보관함 저장, share_plus로 공유 시트
/// 권한 요청은 호출한 쪽(VideoExportNotifier)이 먼저 함
class PlatformExportedVideoDelivery implements ExportedVideoDelivery {
  const PlatformExportedVideoDelivery();

  @override
  Future<void> saveToGallery(String videoPath) async {
    try {
      await Gal.putVideo(videoPath);
    } on GalException catch (error) {
      // 요청 뒤 설정에서 끄거나 OS 제한(자녀 보호 등)으로 저장 순간 거부된 경우
      if (error.type == GalExceptionType.accessDenied) {
        throw const PhotoSaveAccessDeniedException();
      }
      rethrow;
    }
  }

  @override
  Future<void> share(String videoPath) async {
    await SharePlus.instance.share(
      ShareParams(files: <XFile>[XFile(videoPath)]),
    );
  }
}
