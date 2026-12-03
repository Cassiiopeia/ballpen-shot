import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_streak.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_stroke_renderer.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 궤적 그리기: 현재 영상 시각 > 그 시각 프레임 좌표 표본 > 보이는 구간과 불투명도 > 선 그리기
/// 시각 변화는 repaint로 다시 그림, 표본(카메라 움직임 없으면 곡선 표본 그대로)과 size가 같으면 화면 좌표 재사용
class TrajectoryPainter extends CustomPainter {
  TrajectoryPainter({
    required this.curve,
    required this.style,
    required this.readPosition,
    required this.isFullPathVisible,
    required Listenable repaint,
    this.readIsPlaying,
    this.cameraMotion,
  }) : _referenceWidthPixels = _videoReferenceWidthPixels,
       _strokeRenderer = TrajectoryStrokeRenderer(style),
       super(repaint: repaint);

  /// 정적 미리보기: 고정 포물선, 꼬리나 잔상이 있는 스타일은 머리가 날아가는 시각에 고정
  TrajectoryPainter.preview({required this.style})
    : curve = _previewCurve,
      readPosition = _readPreviewPosition,
      readIsPlaying = null,
      cameraMotion = null,
      isFullPathVisible =
          style.tail == TrajectoryTail.full &&
          style.streakLevel == TrajectoryEffectLevel.off,
      _referenceWidthPixels = _previewReferenceWidthPixels,
      _strokeRenderer = TrajectoryStrokeRenderer(style);

  /// 보관함 칸 그림: 찍은 궤적 전체를 정적으로 한 번 그림 (카메라 움직임은 미리보기 장면인 0초 기준)
  TrajectoryPainter.thumbnail({
    required this.curve,
    required this.style,
    this.cameraMotion,
  }) : readPosition = _readThumbnailPosition,
       readIsPlaying = null,
       isFullPathVisible = true,
       _referenceWidthPixels = _previewReferenceWidthPixels,
       _strokeRenderer = TrajectoryStrokeRenderer(style);

  // thickness 기준 폭 (논리 픽셀): 영상 위, 작은 미리보기
  static const double _videoReferenceWidthPixels = 390;
  static const double _previewReferenceWidthPixels = 130;

  // 꼬리 길이 (진행률 기준)
  static const double _longTailProgressLength = 0.45;
  static const double _shortTailProgressLength = 0.18;

  // 페이드 아웃 시간: TrajectoryFadeOut (착지 후 유지 > 사라짐)

  // 미리보기에서 꼬리 스타일의 머리 위치 (진행률)
  static const double _previewTailHeadProgress = 0.8;

  // 미리보기 포물선: 왼쪽 아래 > 꼭대기 > 오른쪽 아래 (정규화 좌표, 같은 시간 간격)
  static const Duration _previewSpanDuration = Duration(milliseconds: 250);
  static const List<Offset> _previewPositions = <Offset>[
    Offset(0.12, 0.82),
    Offset(0.33, 0.41),
    Offset(0.525, 0.26),
    Offset(0.71, 0.36),
    Offset(0.88, 0.72),
  ];

  static final TrajectoryCurve _previewCurve =
      TrajectoryCurve.fromPoints(<TrajectoryPoint>[
        for (var index = 0; index < _previewPositions.length; index++)
          TrajectoryPoint(
            time: _previewSpanDuration * index,
            position: _previewPositions[index],
          ),
      ]);

  final TrajectoryCurve curve;
  final TrajectoryStyle style;

  // 매 프레임 현재 영상 시각
  final Duration Function() readPosition;
  final bool isFullPathVisible;

  // 매 프레임 재생 여부 (정지 중이면 속도 잔상 없음), null이면 항상 재생 중
  final bool Function()? readIsPlaying;

  // 곡선 표본 좌표의 카메라 움직임 (null: 화면 좌표 그대로)
  final CameraMotionTrack? cameraMotion;

  final double _referenceWidthPixels;
  final TrajectoryStrokeRenderer _strokeRenderer;
  final TrajectoryVisiblePath _visiblePath = TrajectoryVisiblePath();

  // 마지막으로 옮긴 시각과 그 프레임 좌표 표본 (같은 시각 다시 그리기는 재사용)
  Duration? _frameSamplesTime;
  List<Offset> _frameSamples = const <Offset>[];

  static Duration _readThumbnailPosition() => Duration.zero;

  static Duration _readPreviewPosition() =>
      _previewCurve.endTime * _previewTailHeadProgress;

  @override
  void paint(Canvas canvas, Size size) {
    if (curve.isEmpty || size.isEmpty) {
      return;
    }
    var startProgress = 0.0;
    var endProgress = 1.0;
    var opacity = 1.0;
    var streakLengthPixels = 0.0;
    final time = readPosition();
    if (!isFullPathVisible) {
      if (time < curve.startTime) {
        return;
      }
      opacity = _fadeOpacityAt(time);
      if (opacity <= 0) {
        return;
      }
      endProgress = curve.progressAt(time);
      startProgress = _tailStartProgress(endProgress);
      streakLengthPixels = _streakLengthPixelsAt(time, size);
    }

    final strokeWidthPixels =
        style.thickness * size.width / _referenceWidthPixels;
    // 화면 밖 구간은 잘라 냄 (선 굵기·지면 페이드 그림이 영역 밖으로 번지지 않게)
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    _visiblePath.update(
      samples: _samplesInFrameAt(time),
      isGroundPath: curve.isPathFollowing,
      size: size,
      startProgress: startProgress,
      endProgress: endProgress,
    );
    _strokeRenderer.draw(
      canvas,
      _visiblePath,
      strokeWidthPixels: strokeWidthPixels,
      opacity: opacity,
      streakLengthPixels: streakLengthPixels,
    );
    canvas.restore();
  }

  /// 영상 시각 > 그 시각 프레임 좌표의 곡선 표본 (카메라 움직임 없으면 곡선 표본 그대로)
  List<Offset> _samplesInFrameAt(Duration time) {
    final CameraMotionTrack? motion = cameraMotion;
    if (motion == null) return curve.samples;
    if (time != _frameSamplesTime) {
      _frameSamplesTime = time;
      _frameSamples = <Offset>[
        for (final Offset sample in curve.samples)
          motion.toFramePosition(sample, time),
      ];
    }
    return _frameSamples;
  }

  /// 영상 시각 > 속도 잔상 길이: 머리의 화면상 속도에 비례, 정지 중이면 0
  double _streakLengthPixelsAt(Duration time, Size size) {
    if (style.streakLevel == TrajectoryEffectLevel.off ||
        !(readIsPlaying?.call() ?? true)) {
      return 0;
    }
    final headVelocity = curve.headVelocityAt(time);
    return TrajectoryStreak.lengthPixels(
      level: style.streakLevel,
      speedPixelsPerSecond: Offset(
        headVelocity.dx * size.width,
        headVelocity.dy * size.height,
      ).distance,
      canvasWidthPixels: size.width,
    );
  }

  /// 머리 진행률 > 꼬리 끝 진행률
  double _tailStartProgress(double headProgress) {
    final tailProgressLength = switch (style.tail) {
      TrajectoryTail.full => 1.0,
      TrajectoryTail.long => _longTailProgressLength,
      TrajectoryTail.short => _shortTailProgressLength,
    };
    return math.max(0.0, headProgress - tailProgressLength);
  }

  /// 페이드 아웃: endTime 이후 1초 유지 > 0.5초 동안 1 > 0, 꺼져 있으면 항상 1
  double _fadeOpacityAt(Duration time) {
    final fadeStartTime = curve.endTime + TrajectoryFadeOut.holdDuration;
    if (!style.isFadeOutEnabled || time <= fadeStartTime) {
      return 1;
    }
    final elapsedRatio =
        (time - fadeStartTime).inMicroseconds /
        TrajectoryFadeOut.fadeDuration.inMicroseconds;
    return (1 - elapsedRatio).clamp(0.0, 1.0);
  }

  @override
  bool shouldRepaint(TrajectoryPainter oldDelegate) =>
      !identical(oldDelegate.curve, curve) ||
      oldDelegate.style != style ||
      oldDelegate.cameraMotion != cameraMotion ||
      oldDelegate.isFullPathVisible != isFullPathVisible;
}
