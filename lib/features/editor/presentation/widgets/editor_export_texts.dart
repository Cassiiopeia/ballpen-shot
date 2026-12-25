import 'package:ballpen_shot/core/format/file_size_label_formatter.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상 저장 시트의 문구: 예상 크기, 저장·공유 안내, 실패 안내
abstract final class EditorExportTexts {
  // 예상 크기는 MB 단위로 반올림해 보임 (소수점 없음)
  static const int _bytesPerMegabyte = 1024 * 1024;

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
  static String deliveryNoticeOf(
    AppLocalizations texts,
    VideoExportDeliveryNotice notice,
  ) => switch (notice) {
    VideoExportDeliveryNotice.savedToGallery => texts.editorSavedToGallery,
    VideoExportDeliveryNotice.galleryFailed => texts.editorGallerySaveFailed,
    VideoExportDeliveryNotice.galleryAccessDenied => texts.editorPhotoAccessOff,
    VideoExportDeliveryNotice.shareFailed => texts.editorShareFailed,
    VideoExportDeliveryNotice.none => '',
  };

  /// 실패 사유 > 해야 할 일을 알리는 안내 (제목 말고 더 알릴 것이 없으면 null)
  static String? failureMessageOf(
    AppLocalizations texts,
    FailureReason? reason,
  ) => switch (reason) {
    FailureReason.fileAccess => texts.editorExportFileFailed,
    FailureReason.invalidState => texts.editorExportNoLine,
    _ => null,
  };
}
