import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';

import 'package:ballpen_shot/features/video_import/application/temporary_video_copies.dart';

/// 영상 고르기 결과 상태: opened 한 개 재생 준비 완료, multiple 여러 개 골라 분석 대기열로,
/// cancelled 고르지 않음, failed 열기 실패
enum SwingVideoPickStatus { opened, multiple, cancelled, failed }

/// 영상 고르기 결과: 상태 + 준비된 컨트롤러·원본 경로·임시 사본·분석 구간(opened일 때만), 여러 개면 경로 목록과 가져오지 못해 건너뛴 개수(multiple일 때만)
class SwingVideoPickResult {
  const SwingVideoPickResult.opened(
    VideoPlayerController this.controller, {
    this.sourceVideoPath,
    this.temporaryVideoPaths = const <String>[],
    this.analysisRange,
  }) : status = SwingVideoPickStatus.opened,
       videoPaths = const <String>[],
       skippedCount = 0;
  const SwingVideoPickResult.multiple(this.videoPaths, {this.skippedCount = 0})
    : status = SwingVideoPickStatus.multiple,
      analysisRange = null,
      controller = null,
      sourceVideoPath = null,
      temporaryVideoPaths = const <String>[];
  const SwingVideoPickResult.cancelled()
    : status = SwingVideoPickStatus.cancelled,
      analysisRange = null,
      controller = null,
      sourceVideoPath = null,
      temporaryVideoPaths = const <String>[],
      videoPaths = const <String>[],
      skippedCount = 0;
  const SwingVideoPickResult.failed()
    : status = SwingVideoPickStatus.failed,
      analysisRange = null,
      controller = null,
      sourceVideoPath = null,
      temporaryVideoPaths = const <String>[],
      videoPaths = const <String>[],
      skippedCount = 0;

  final SwingVideoPickStatus status;

  // 분석 전에 고른 구간 (null 이면 전체, #738)
  final AnalysisRange? analysisRange;

  /// 열린 영상에 분석 구간을 붙인 사본
  SwingVideoPickResult withAnalysisRange(AnalysisRange? range) =>
      SwingVideoPickResult.opened(
        controller!,
        sourceVideoPath: sourceVideoPath,
        temporaryVideoPaths: temporaryVideoPaths,
        analysisRange: range,
      );

  // 소유권은 받는 쪽 (dispose 책임)
  final VideoPlayerController? controller;

  // 고른 영상 파일 경로 (샷 저장 시 복사 원본, 웹은 null)
  final String? sourceVideoPath;

  // 여는 동안 생긴 임시 사본 (선택기 사본, SDR 사본): 샷이 저장됐으면 편집 화면이 닫힌 뒤 삭제
  final List<String> temporaryVideoPaths;

  /// 임시 사본 삭제: 보관함에 샷이 저장되고 플레이어를 다 쓴 뒤 호출
  Future<void> releaseTemporaryVideos() async {
    for (final String path in temporaryVideoPaths) {
      await const TemporaryVideoCopies().delete(path);
    }
  }

  // 고른 영상 파일 경로들 (고른 순서)
  final List<String> videoPaths;

  // 고른 것 중 복사하지 못해 건너뛴 영상 수 (저장 공간 부족, 사진 보관함에서 내려받기 실패)
  final int skippedCount;
}
