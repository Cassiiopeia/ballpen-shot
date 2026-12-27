import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_accent_timing.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_frame.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_streak.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_accent_layer.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_landing_marker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_stroke_renderer.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 궤적 그리기: 그 순간 그릴 내용(TrajectoryFrameResolver) > 픽셀
/// 관측·예측(가상 구간, 외삽 꼬리) 구분 없이 한 선으로, 화면 밖 곡선은 캔버스 경계에서 잘림
/// 흐름·정점은 선 위, 착지 효과는 선이 사라진 뒤에도 끝날 때까지 (TrajectoryAccentTiming)
/// 시각 변화는 repaint로 다시 그림, 표본(카메라 움직임 없으면 곡선 표본 그대로)과 size가 같으면 화면 좌표 재사용
class TrajectoryPainter extends CustomPainter {
  TrajectoryPainter({
    required TrajectoryCurve curve,
    required TrajectoryStyle style,
    required Duration Function() readPosition,
    required bool isFullPathVisible,
    required Listenable repaint,
    bool Function()? readIsPlaying,
    CameraMotionTrack? cameraMotion,
    Duration? visibleUntil,
    bool isLandingEnd = true,
    List<double>? sampleCameraDistances,
  }) : this._playing(
         line: TrajectoryLine(
           curve: curve,
           cameraMotion: cameraMotion,
           visibleUntil: visibleUntil,
           isLandingEnd: isLandingEnd,
         ),
         style: style,
         readPosition: readPosition,
         isFullPathVisible: isFullPathVisible,
         repaint: repaint,
         readIsPlaying: readIsPlaying,
         sampleCameraDistances: sampleCameraDistances,
       );

  /// 타구의 선 (편집 화면, 저장 영상), isLandingHidden: 착지 자리와 착지 효과 숨김
  TrajectoryPainter.flight({
    required BallFlight flight,
    required TrajectoryStyle style,
    required Duration Function() readPosition,
    required bool isFullPathVisible,
    required Listenable repaint,
    bool Function()? readIsPlaying,
    bool isLandingHidden = false,
    Duration? sceneTime,
  }) : this._playing(
         line: TrajectoryFrameResolver.lineOf(
           flight,
           isLandingHidden: isLandingHidden,
         ),
         style: style,
         readPosition: readPosition,
         isFullPathVisible: isFullPathVisible,
         repaint: repaint,
         readIsPlaying: readIsPlaying,
         sceneTime: sceneTime,
       );

  TrajectoryPainter._playing({
    required this.line,
    required this.style,
    required this.readPosition,
    required this.isFullPathVisible,
    required Listenable repaint,
    this.readIsPlaying,
    this.sampleCameraDistances,
    this.sceneTime,
  }) : _previewProgress = null,
       thumbnailFrameTime = null,
       visibleWidthPixels = null,
       _isStill = false,
       _referenceWidthPixels = _videoReferenceWidthPixels,
       _strokeRenderer = TrajectoryStrokeRenderer(style),
       super(repaint: repaint);

  /// 코스 미리보기: 진행값이 없으면 꼬리와 잔상이 보이는 시각에 고정
  /// isVideoScale: 영상 위와 같은 선 굵기 (큰 미리보기)
  TrajectoryPainter.preview({
    required this.style,
    bool isVideoScale = false,
    Animation<double>? progress,
  }) : _previewProgress = progress,
       line = TrajectoryLine(curve: _previewCurve),
       readPosition = progress == null
           ? _readPreviewPosition
           : (() => _previewCurve.endTime * progress.value),
       readIsPlaying = null,
       thumbnailFrameTime = null,
       visibleWidthPixels = null,
       sceneTime = null,
       _isStill = false,
       sampleCameraDistances = null,
       isFullPathVisible = progress == null && _isPreviewFullPath(style),
       _referenceWidthPixels = isVideoScale
           ? _videoReferenceWidthPixels
           : _previewReferenceWidthPixels,
       _strokeRenderer = TrajectoryStrokeRenderer(style),
       super(repaint: progress);

  /// 코스 미리보기가 멈춰 있는 위치 (진행률): 전체 선 모양이면 끝까지, 꼬리가 보이는 모양이면 머리 위치
  static double previewRestProgressOf(TrajectoryStyle style) =>
      _isPreviewFullPath(style) ? 1 : _previewTailHeadProgress;

  static bool _isPreviewFullPath(TrajectoryStyle style) =>
      style.tail == TrajectoryTail.full &&
      style.streakLevel == TrajectoryEffectLevel.off &&
      style.headEffect == TrajectoryHeadEffect.none;

  /// 정지 사진 위의 선 전체를 한 번 그림 (카메라 움직임은 사진의 영상 시각 기준, 없으면 첫 장면)
  TrajectoryPainter.thumbnail({
    required TrajectoryCurve curve,
    required TrajectoryStyle style,
    CameraMotionTrack? cameraMotion,
    bool isLandingEnd = true,
    List<double>? sampleCameraDistances,
    Duration? thumbnailFrameTime,
  }) : this._still(
         line: TrajectoryLine(
           curve: curve,
           cameraMotion: cameraMotion,
           isLandingEnd: isLandingEnd,
         ),
         style: style,
         thumbnailFrameTime: thumbnailFrameTime,
         sampleCameraDistances: sampleCameraDistances,
       );

  /// 보관함 칸의 타구 선
  /// visibleWidthPixels: 화면에 보이는 칸 폭, 굵기·착지 표시 크기가 영상 비율과 무관해짐 (#660)
  TrajectoryPainter.flightThumbnail({
    required BallFlight flight,
    required TrajectoryStyle style,
    required double visibleWidthPixels,
    Duration? thumbnailFrameTime,
  }) : this._still(
         line: TrajectoryFrameResolver.stillLineOf(flight, thumbnailFrameTime),
         style: style,
         thumbnailFrameTime: thumbnailFrameTime,
         visibleWidthPixels: visibleWidthPixels,
       );

  TrajectoryPainter._still({
    required this.line,
    required this.style,
    this.thumbnailFrameTime,
    this.sampleCameraDistances,
    this.visibleWidthPixels,
  }) : _previewProgress = null,
       readPosition = _readThumbnailPosition,
       readIsPlaying = null,
       isFullPathVisible = true,
       sceneTime = null,
       _isStill = true,
       _referenceWidthPixels = _previewReferenceWidthPixels,
       _strokeRenderer = TrajectoryStrokeRenderer(style);

  // thickness 기준 폭 (논리 픽셀): 영상 위, 작은 미리보기
  static const double _videoReferenceWidthPixels = 390;
  static const double _previewReferenceWidthPixels = 130;

  /// 미리보기 선의 비행 시간 (진행값 1 = 착지, 1보다 크면 착지 뒤 시간)
  static Duration get previewFlightDuration => _previewCurve.endTime;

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

  final Animation<double>? _previewProgress;
  // 캔버스가 화면보다 넓게 그려질 때 보이는 폭 (null: 캔버스 폭)
  final double? visibleWidthPixels;
  final TrajectoryLine line;
  final TrajectoryStyle style;

  // 매 프레임 현재 영상 시각
  final Duration Function() readPosition;

  // 정지 장면 위에 그릴 때 그 장면의 시각 (null: 현재 영상 시각의 장면)
  final Duration? sceneTime;

  // 보관함 칸 사진의 영상 시각 (null: 첫 장면)
  final Duration? thumbnailFrameTime;
  final bool isFullPathVisible;

  // 매 프레임 재생 여부 (정지 중이면 속도 잔상 없음), null이면 항상 재생 중
  final bool Function()? readIsPlaying;

  // 원근 입력: 곡선 표본과 같은 순서의 표본별 카메라 거리 (물리 궤적 3D 투영, 단위 무관)
  // null 또는 길이가 다르면 화면 경로 길이로 거리 추정 (TrajectoryDepth)
  final List<double>? sampleCameraDistances;

  // 정지 사진 위의 선 (StillMoment)
  final bool _isStill;
  final double _referenceWidthPixels;
  final TrajectoryStrokeRenderer _strokeRenderer;
  final TrajectoryVisiblePath _visiblePath = TrajectoryVisiblePath();
  final TrajectoryLandingMarker _landingMarker = TrajectoryLandingMarker();
  final TrajectoryAccentLayer _accentLayer = TrajectoryAccentLayer();

  final TrajectoryFrameSampleCache _sampleCache = TrajectoryFrameSampleCache();

  static Duration _readThumbnailPosition() => Duration.zero;

  static Duration _readPreviewPosition() =>
      _previewCurve.endTime * _previewTailHeadProgress;

  @override
  void paint(Canvas canvas, Size size) {
    if (line.curve.isEmpty || size.isEmpty) return;
    final TrajectoryFrame? frame = TrajectoryFrameResolver.resolve(
      line,
      style,
      _isStill
          ? StillMoment(photoTime: thumbnailFrameTime)
          : PlayingMoment(
              drawTime: readPosition(),
              isFullPathVisible: isFullPathVisible,
              sceneTime: sceneTime,
            ),
      _sampleCache,
    );
    if (frame == null) return;
    final strokeWidthPixels =
        style.thickness *
        (visibleWidthPixels ?? size.width) /
        _referenceWidthPixels;
    // 화면 밖 구간은 잘라 냄 (선 굵기·지면 페이드 그림이 영역 밖으로 번지지 않게)
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    final visibleRange = frame.visibleRange;
    if (visibleRange != null) {
      _drawLine(canvas, size, frame, visibleRange, strokeWidthPixels);
      _drawBounce(canvas, size, frame.bounceSamples, strokeWidthPixels);
    } else {
      // 선은 다 사라짐: 착지 효과 위치만 계산
      _updateVisiblePath(frame.samples, size, 1, 1);
    }
    final landingProgress = frame.landingEffectProgress;
    if (landingProgress != null) {
      final lastSampleIndex = _visiblePath.lastSampleIndex;
      _accentLayer.drawLanding(
        canvas,
        effect: style.landingEffect,
        center: _visiblePath.screenSamples.last,
        progress: landingProgress,
        landingWidthPixels:
            strokeWidthPixels *
            math.max(
              _visiblePath.depthWidthFactorAt(lastSampleIndex),
              TrajectoryAccentLayer.minimumAccentWidthRatio,
            ),
        color: _strokeRenderer.colorAt(1),
      );
    }
    canvas.restore();
  }

  /// 보이는 구간 선: 한 선 > 흐름 > 정점 > 착지 자리
  void _drawLine(
    Canvas canvas,
    Size size,
    TrajectoryFrame frame,
    ({double start, double end}) visibleRange,
    double strokeWidthPixels,
  ) {
    final streakLengthPixels = isFullPathVisible
        ? 0.0
        : _streakLengthPixelsAt(frame.drawTime, size);
    final flyingHead = frame.isHeadFlying
        ? (curve: line.curve, time: frame.drawTime)
        : null;
    _updateVisiblePath(
      frame.samples,
      size,
      visibleRange.start,
      visibleRange.end,
    );
    _strokeRenderer.draw(
      canvas,
      _visiblePath,
      strokeWidthPixels: strokeWidthPixels,
      streakLengthPixels: streakLengthPixels,
      flyingHead: flyingHead,
    );
    _drawLineAccents(canvas, visibleRange, frame.drawTime, strokeWidthPixels);
    if (frame.isLandingMarkerShown) {
      _landingMarker.draw(
        canvas,
        center: _visiblePath.screenSamples.last,
        strokeWidthPixels: strokeWidthPixels,
      );
    }
  }

  /// 착지 뒤 튐: 선 끝 색의 가는 선 (#241)
  void _drawBounce(
    Canvas canvas,
    Size size,
    List<Offset> bounceSamples,
    double strokeWidthPixels,
  ) {
    if (bounceSamples.length < 2) return;
    final Path path = Path()
      ..addPolygon(<Offset>[
        for (final Offset sample in bounceSamples)
          Offset(sample.dx * size.width, sample.dy * size.height),
      ], false);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        // 선 끝의 원근 굵기에 맞춤
        ..strokeWidth =
            strokeWidthPixels *
            _visiblePath.depthWidthFactorAt(_visiblePath.lastSampleIndex)
        ..color = _strokeRenderer.colorAt(1),
    );
  }

  /// 선 위 강조: 흐름(마지막 조각 위), 정점 반짝임
  void _drawLineAccents(
    Canvas canvas,
    ({double start, double end}) visibleRange,
    Duration time,
    double strokeWidthPixels,
  ) {
    final flowPhase = style.isFlowEnabled
        ? TrajectoryAccentTiming.flowPhaseAt(line.curve, time)
        : null;
    if (flowPhase != null) {
      _accentLayer.drawFlow(
        canvas,
        _visiblePath,
        phase: flowPhase,
        strokeWidthPixels: strokeWidthPixels,
        colorAt: _strokeRenderer.colorAt,
      );
    }
    if (style.hasApexMarker) {
      _accentLayer.drawApex(
        canvas,
        _visiblePath,
        startProgress: visibleRange.start,
        endProgress: visibleRange.end,
        strokeWidthPixels: strokeWidthPixels,
        color: _strokeRenderer.colorAt(0.5),
      );
    }
  }

  void _updateVisiblePath(
    List<Offset> samples,
    Size size,
    double startProgress,
    double endProgress,
  ) {
    _visiblePath.update(
      samples: samples,
      isGroundPath: line.curve.isPathFollowing,
      size: size,
      startProgress: startProgress,
      endProgress: endProgress,
      cameraDistances: sampleCameraDistances,
    );
  }

  /// 영상 시각 > 속도 잔상 길이: 머리의 화면상 속도에 비례, 정지 중이면 0
  double _streakLengthPixelsAt(Duration time, Size size) {
    if (style.streakLevel == TrajectoryEffectLevel.off ||
        !(readIsPlaying?.call() ?? true)) {
      return 0;
    }
    final headVelocity = line.curve.headVelocityAt(time);
    return TrajectoryStreak.lengthPixels(
      level: style.streakLevel,
      speedPixelsPerSecond: Offset(
        headVelocity.dx * size.width,
        headVelocity.dy * size.height,
      ).distance,
      canvasWidthPixels: size.width,
    );
  }

  @override
  bool shouldRepaint(TrajectoryPainter oldDelegate) =>
      !identical(oldDelegate._previewProgress, _previewProgress) ||
      !identical(oldDelegate.line.curve, line.curve) ||
      oldDelegate.style != style ||
      oldDelegate.visibleWidthPixels != visibleWidthPixels ||
      oldDelegate.line.cameraMotion != line.cameraMotion ||
      oldDelegate.line.visibleUntil != line.visibleUntil ||
      oldDelegate.line.isLandingEnd != line.isLandingEnd ||
      oldDelegate.thumbnailFrameTime != thumbnailFrameTime ||
      oldDelegate.sceneTime != sceneTime ||
      !identical(oldDelegate.sampleCameraDistances, sampleCameraDistances) ||
      oldDelegate.isFullPathVisible != isFullPathVisible;
}
