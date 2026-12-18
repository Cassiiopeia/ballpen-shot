import 'package:video_player/video_player.dart';

/// 영상 고르기 결과 상태: opened 한 개 재생 준비 완료, multiple 여러 개 골라 분석 대기열로,
/// cancelled 고르지 않음, failed 열기 실패
enum SwingVideoPickStatus { opened, multiple, cancelled, failed }

/// 영상 고르기 결과: 상태 + 준비된 컨트롤러와 원본 경로(opened일 때만), 여러 개면 경로 목록과 가져오지 못해 건너뛴 개수(multiple일 때만)
class SwingVideoPickResult {
  const SwingVideoPickResult.opened(
    VideoPlayerController this.controller, {
    this.sourceVideoPath,
  }) : status = SwingVideoPickStatus.opened,
       videoPaths = const <String>[],
       skippedCount = 0;
  const SwingVideoPickResult.multiple(this.videoPaths, {this.skippedCount = 0})
    : status = SwingVideoPickStatus.multiple,
      controller = null,
      sourceVideoPath = null;
  const SwingVideoPickResult.cancelled()
    : status = SwingVideoPickStatus.cancelled,
      controller = null,
      sourceVideoPath = null,
      videoPaths = const <String>[],
      skippedCount = 0;
  const SwingVideoPickResult.failed()
    : status = SwingVideoPickStatus.failed,
      controller = null,
      sourceVideoPath = null,
      videoPaths = const <String>[],
      skippedCount = 0;

  final SwingVideoPickStatus status;

  // 소유권은 받는 쪽 (dispose 책임)
  final VideoPlayerController? controller;

  // 고른 영상 파일 경로 (샷 저장 시 복사 원본, 웹은 null)
  final String? sourceVideoPath;

  // 고른 영상 파일 경로들 (고른 순서)
  final List<String> videoPaths;

  // 고른 것 중 복사하지 못해 건너뛴 영상 수 (저장 공간 부족, 사진 보관함에서 내려받기 실패)
  final int skippedCount;
}
