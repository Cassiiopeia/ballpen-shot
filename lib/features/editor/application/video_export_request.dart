import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/editor/application/supported_slow_factor.dart';
import 'package:ballpen_shot/features/library/domain/output_timeline.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/library/domain/shot_clip_edit.dart';
import 'package:ballpen_shot/features/library/domain/shot_frame.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 내보내기 요청: 원본 영상과 그 위에 입힐 편집 내용 (시작 시점의 값 고정)
@immutable
class VideoExportRequest {
  const VideoExportRequest({
    required this.sourceVideoPath,
    required this.videoDuration,
    required this.videoAspectRatio,
    required this.videoFramesPerSecond,
    required this.flights,
    required this.style,
    required this.options,
    required this.isMirrored,
    this.overlay = ShotOverlay.none,
    this.isOverlayMotionEnabled = true,
    this.trim,
    this.clipEdit = ShotClipEdit.none,
  });

  final String sourceVideoPath;
  final Duration videoDuration;
  // 화면에 보이는 방향 기준 가로 / 세로
  final double videoAspectRatio;
  // 모르면 0 (겹침 그림 초당 장수 상한을 씀)
  final double videoFramesPerSecond;
  final List<BallFlight> flights;
  final TrajectoryStyle style;
  final VideoExportOptions options;
  final bool isMirrored;
  // 영상 위 부가 요소 (표식·수치·스코어 표시 보이는 구간을 겹침 그림 계획에 포함)
  final ShotOverlay overlay;
  // 수치 올라가기·페이드 (동작 줄이기면 false)
  final bool isOverlayMotionEnabled;
  // 남길 구간 (null: 영상 전체), 구간 밖은 읽지도 인코딩하지도 않음
  final ShotTrimRange? trim;
  // 소리 끄기 같은 영상 자체 편집
  final ShotClipEdit clipEdit;

  /// 원본 시각 <-> 저장 시각 (자르기, 저장 배속, 느린 구간)
  OutputTimeline get timeline => OutputTimeline.of(
    videoDuration: videoDuration,
    trim: trim,
    baseSpeed: options.playbackSpeed.factor,
    slowFactor: clipEdit.supportedSlowFactor,
    flights: flights,
  );

  /// 저장에 남길 영상 영역
  ShotFrameArea get frame => ShotFrame.of(
    flights: flights,
    aspectRatio: clipEdit.aspectRatio,
    chosenCenter: clipEdit.frameCenter,
    videoAspectRatio: videoAspectRatio,
    isMirrored: isMirrored,
  );
}
