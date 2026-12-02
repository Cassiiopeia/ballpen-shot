import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';

/// 내보낸 영상 전달: gal로 사진 보관함 저장, share_plus로 공유 시트
class PlatformExportedVideoDelivery implements ExportedVideoDelivery {
  const PlatformExportedVideoDelivery();

  @override
  Future<void> saveToGallery(String videoPath) async {
    // 권한이 없으면 요청 (거부되면 아래 저장에서 예외)
    if (!await Gal.hasAccess()) await Gal.requestAccess();
    await Gal.putVideo(videoPath);
  }

  @override
  Future<void> share(String videoPath) async {
    await SharePlus.instance.share(
      ShareParams(files: <XFile>[XFile(videoPath)]),
    );
  }
}
