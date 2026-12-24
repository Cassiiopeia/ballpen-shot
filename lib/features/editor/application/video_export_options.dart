import 'package:flutter/foundation.dart';

/// 출력 해상도: original 원본 그대로, p1080·p720 짧은 변이 1080·720 (원본이 더 작으면 키우지 않음)
enum ExportResolution {
  original(null),
  p1080(1080),
  p720(720);

  const ExportResolution(this.shortSidePixels);

  // null: 원본 크기 유지
  final int? shortSidePixels;
}

/// 궤적 표시 방식: drawAlongPlayback 재생에 맞춰 그려짐, showFullPath 처음부터 전체 경로 표시
enum ExportTrajectoryDisplay { drawAlongPlayback, showFullPath }

/// 출력 배속: normal 원래 속도, half 0.5배 (느린 화면)
enum ExportPlaybackSpeed {
  normal(1),
  half(0.5);

  const ExportPlaybackSpeed(this.factor);

  final double factor;
}

/// 저장 후 동작: saveToGallery 갤러리에 저장, share 공유 시트 열기
enum ExportAfterAction { saveToGallery, share }

/// 영상 저장 옵션: 해상도, 궤적 포함 여부, 궤적 표시 방식, 배속, 저장 후 동작
@immutable
class VideoExportOptions {
  const VideoExportOptions({
    this.resolution = ExportResolution.original,
    this.isTrajectoryIncluded = true,
    this.trajectoryDisplay = ExportTrajectoryDisplay.drawAlongPlayback,
    this.playbackSpeed = ExportPlaybackSpeed.normal,
    this.afterAction = ExportAfterAction.saveToGallery,
  });

  final ExportResolution resolution;
  // false: 궤적 없이 원본 영상 그대로 (해상도·배속만 적용)
  final bool isTrajectoryIncluded;
  final ExportTrajectoryDisplay trajectoryDisplay;
  final ExportPlaybackSpeed playbackSpeed;
  final ExportAfterAction afterAction;

  bool get isFullPathVisible =>
      trajectoryDisplay == ExportTrajectoryDisplay.showFullPath;

  /// 무료 저장 값: 원래 속도, 기본 표시 (고른 값은 남아 구매하면 돌아옴)
  VideoExportOptions toFreeChoices() => copyWith(
    trajectoryDisplay: ExportTrajectoryDisplay.drawAlongPlayback,
    playbackSpeed: ExportPlaybackSpeed.normal,
  );

  VideoExportOptions copyWith({
    ExportResolution? resolution,
    bool? isTrajectoryIncluded,
    ExportTrajectoryDisplay? trajectoryDisplay,
    ExportPlaybackSpeed? playbackSpeed,
    ExportAfterAction? afterAction,
  }) {
    return VideoExportOptions(
      resolution: resolution ?? this.resolution,
      isTrajectoryIncluded: isTrajectoryIncluded ?? this.isTrajectoryIncluded,
      trajectoryDisplay: trajectoryDisplay ?? this.trajectoryDisplay,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      afterAction: afterAction ?? this.afterAction,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VideoExportOptions &&
      other.resolution == resolution &&
      other.isTrajectoryIncluded == isTrajectoryIncluded &&
      other.trajectoryDisplay == trajectoryDisplay &&
      other.playbackSpeed == playbackSpeed &&
      other.afterAction == afterAction;

  @override
  int get hashCode => Object.hash(
    resolution,
    isTrajectoryIncluded,
    trajectoryDisplay,
    playbackSpeed,
    afterAction,
  );
}

/// 영상 저장 옵션 > 예상 파일 크기: 원본 크기 × 면적 비율 ÷ 배속 (실제 인코딩 비트레이트와 다를 수 있는 어림값)
abstract final class VideoExportSizeEstimator {
  static int estimateBytes({
    required int sourceBytes,
    required int sourceShortSidePixels,
    required VideoExportOptions options,
  }) {
    final int? targetShortSide = options.resolution.shortSidePixels;
    final double scale =
        targetShortSide == null ||
            sourceShortSidePixels <= 0 ||
            targetShortSide >= sourceShortSidePixels
        ? 1
        : targetShortSide / sourceShortSidePixels;
    return (sourceBytes * scale * scale / options.playbackSpeed.factor).round();
  }
}
