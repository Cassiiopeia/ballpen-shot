import 'package:video_player/video_player.dart';

/// 영상 고르기 결과 상태: opened 재생 준비 완료, cancelled 고르지 않음, failed 열기 실패
enum SwingVideoPickStatus { opened, cancelled, failed }

/// 영상 고르기 결과: 상태 + 준비된 컨트롤러(opened일 때만)
class SwingVideoPickResult {
  const SwingVideoPickResult.opened(VideoPlayerController this.controller)
    : status = SwingVideoPickStatus.opened;
  const SwingVideoPickResult.cancelled()
    : status = SwingVideoPickStatus.cancelled,
      controller = null;
  const SwingVideoPickResult.failed()
    : status = SwingVideoPickStatus.failed,
      controller = null;

  final SwingVideoPickStatus status;

  // 소유권은 받는 쪽 (dispose 책임)
  final VideoPlayerController? controller;
}
