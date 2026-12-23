import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';

/// 내보내기 단계: idle 대기, running 만드는 중, completed 완료, failed 실패, cancelled 취소됨
enum VideoExportStatus { idle, running, completed, failed, cancelled }

/// 만드는 중 세부 단계: preparingOverlay 궤적 그림 준비, encoding 영상 합성, joining 타구 이어 붙이기
enum VideoExportStage { preparingOverlay, encoding, joining }

/// 완료 후 전달 알림: none 없음, savedToGallery 보관함에 저장함, galleryFailed 보관함 저장 못 함,
/// galleryAccessDenied 사진 저장 권한 없음(권한 시트 표시), shareFailed 공유 못 함
enum VideoExportDeliveryNotice {
  none,
  savedToGallery,
  galleryFailed,
  galleryAccessDenied,
  shareFailed,
}

/// 내보내기 상태: 단계, 진행률(0..1), 완료한 영상 경로, 실패 사유, 전달 알림, 갤러리 저장 여부
@immutable
class VideoExportState {
  const VideoExportState({
    this.status = VideoExportStatus.idle,
    this.progress = 0,
    this.stage = VideoExportStage.preparingOverlay,
    this.outputVideoPath,
    this.failureReason,
    this.deliveryNotice = VideoExportDeliveryNotice.none,
    this.isSavedToGallery = false,
  });

  final VideoExportStatus status;
  final double progress;
  final VideoExportStage stage;
  // completed일 때만
  final String? outputVideoPath;
  // failed일 때만
  final FailureReason? failureReason;
  final VideoExportDeliveryNotice deliveryNotice;
  // 이 결과를 갤러리에 담은 적이 있음 (공유로 알림이 바뀌어도 유지, 중복 저장 방지)
  final bool isSavedToGallery;

  bool get isRunning => status == VideoExportStatus.running;

  VideoExportState withProgress(double progress) => VideoExportState(
    status: status,
    progress: progress,
    stage: stage,
    outputVideoPath: outputVideoPath,
    failureReason: failureReason,
    deliveryNotice: deliveryNotice,
    isSavedToGallery: isSavedToGallery,
  );

  VideoExportState withStage(VideoExportStage stage) => VideoExportState(
    status: status,
    progress: progress,
    stage: stage,
    outputVideoPath: outputVideoPath,
    failureReason: failureReason,
    deliveryNotice: deliveryNotice,
    isSavedToGallery: isSavedToGallery,
  );

  VideoExportState withDeliveryNotice(VideoExportDeliveryNotice notice) =>
      VideoExportState(
        status: status,
        progress: progress,
        stage: stage,
        outputVideoPath: outputVideoPath,
        failureReason: failureReason,
        deliveryNotice: notice,
        isSavedToGallery:
            isSavedToGallery ||
            notice == VideoExportDeliveryNotice.savedToGallery,
      );
}
