import 'package:video_player/video_player.dart';

/// 영상 고르기 결과 상태: opened 재생 준비 완료, cancelled 고르지 않음, failed 열기 실패
enum SwingVideoPickStatus { opened, cancelled, failed }

/// 영상 고르기 결과: 상태 + 준비된 컨트롤러와 원본 경로(opened일 때만)
class SwingVideoPickResult {
  const SwingVideoPickResult.opened(
    VideoPlayerController this.controller, {
    this.sourceVideoPath,
  }) : status = SwingVideoPickStatus.opened;
  const SwingVideoPickResult.cancelled()
    : status = SwingVideoPickStatus.cancelled,
      controller = null,
      sourceVideoPath = null;
  const SwingVideoPickResult.failed()
    : status = SwingVideoPickStatus.failed,
      controller = null,
      sourceVideoPath = null;

  final SwingVideoPickStatus status;

  // 소유권은 받는 쪽 (dispose 책임)
  final VideoPlayerController? controller;

  // 고른 영상 파일 경로 (샷 저장 시 복사 원본, 웹은 null)
  final String? sourceVideoPath;
}
