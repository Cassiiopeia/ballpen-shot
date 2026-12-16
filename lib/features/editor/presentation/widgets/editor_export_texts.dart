import 'package:ballpen_shot/core/format/file_size_label_formatter.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';

/// 영상 저장 시트의 문구: 예상 크기, 저장·공유 안내, 실패 안내
abstract final class EditorExportTexts {
  // 예상 크기는 MB 단위로 반올림해 보임 (소수점 없음)
  static const int _bytesPerMegabyte = 1024 * 1024;

  // 사진 저장 권한 없음 (완료 화면 안내, 권한 시트 한 줄)
  static const String photoAccessOffMessage = '사진 권한이 꺼져 있어요';

  /// 옵션 > 예상 파일 크기: "약 12.3MB"
  static String describeEstimatedSize(
    VideoExportOptions options,
    int sourceVideoBytes,
    int sourceShortSidePixels,
  ) {
    final int estimatedBytes = VideoExportSizeEstimator.estimateBytes(
      sourceBytes: sourceVideoBytes,
      sourceShortSidePixels: sourceShortSidePixels,
      options: options,
    );
    return estimatedBytes >= _bytesPerMegabyte
        ? '${(estimatedBytes / _bytesPerMegabyte).round()}MB'
        : FileSizeLabelFormatter.format(estimatedBytes);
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
    FailureReason.platformCall => '저장하지 못했어요',
    FailureReason.timeout => '저장하지 못했어요',
    FailureReason.invalidState => '이 영상 구간에는 입힐 궤적이 없어요',
    _ => '저장하지 못했어요',
  };
}
