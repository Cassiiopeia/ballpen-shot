import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_options_panel.dart';

/// 영상 저장 시트의 문구: 옵션 요약, 저장·공유 안내, 실패 안내
abstract final class EditorExportTexts {
  // 사진 저장 권한 없음 (완료 화면 안내, 권한 시트 한 줄)
  static const String photoAccessOffMessage = '사진 권한이 꺼져 있어요';

  /// 옵션 > 요약 한 줄: "1080p · 궤적 입힌 영상 · 재생에 맞춰 그려짐 · 0.5배 · 갤러리 저장 · 약 12.3MB"
  static String describeOptions(
    VideoExportOptions options,
    int sourceVideoBytes,
    int sourceShortSidePixels,
  ) {
    final int estimatedBytes = VideoExportSizeEstimator.estimateBytes(
      sourceBytes: sourceVideoBytes,
      sourceShortSidePixels: sourceShortSidePixels,
      options: options,
    );
    return <String>[
      EditorExportOptionsPanel.resolutionLabels[options.resolution]!,
      if (options.isTrajectoryIncluded) ...<String>[
        EditorExportOptionsPanel.trajectoryIncludedLabel,
        EditorExportOptionsPanel.displayLabels[options.trajectoryDisplay]!,
      ] else
        EditorExportOptionsPanel.trajectoryExcludedLabel,
      EditorExportOptionsPanel.speedLabels[options.playbackSpeed]!,
      EditorExportOptionsPanel.afterActionLabels[options.afterAction]!,
      '약 ${_formatBytes(estimatedBytes)}',
    ].join(' · ');
  }

  static String _formatBytes(int bytes) {
    const int bytesPerKilobyte = 1024;
    const int bytesPerMegabyte = bytesPerKilobyte * 1024;
    return bytes >= bytesPerMegabyte
        ? '${(bytes / bytesPerMegabyte).toStringAsFixed(1)}MB'
        : '${(bytes / bytesPerKilobyte).round()}KB';
  }

  /// 저장·공유 결과 > 완료 화면 안내 (없으면 빈 문자열)
  static String deliveryNoticeOf(VideoExportDeliveryNotice notice) =>
      switch (notice) {
        VideoExportDeliveryNotice.savedToGallery => '갤러리에 저장했어요',
        VideoExportDeliveryNotice.galleryFailed => '갤러리에 저장하지 못했어요',
        VideoExportDeliveryNotice.galleryAccessDenied => photoAccessOffMessage,
        VideoExportDeliveryNotice.shareFailed => '공유하지 못했어요',
        VideoExportDeliveryNotice.none => '',
      };

  /// 실패 사유 > 사용자에게 보이는 안내 (사유별로 해야 할 일을 알림)
  static String failureMessageOf(FailureReason? reason) => switch (reason) {
    FailureReason.fileAccess => '저장 공간이 부족하거나 영상 파일을 읽을 수 없어요',
    FailureReason.platformCall => '영상 변환 중 오류가 났어요. 잠시 뒤 다시 시도해 주세요',
    FailureReason.timeout => '시간이 너무 오래 걸렸어요. 다시 시도해 주세요',
    FailureReason.invalidState => '이 영상 구간에는 입힐 궤적이 없어요',
    _ => '알 수 없는 오류가 났어요. 다시 시도해 주세요',
  };
}
