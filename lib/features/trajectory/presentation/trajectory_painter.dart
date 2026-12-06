import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_accent_timing.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_streak.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_segments.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_visible_range.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_accent_layer.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_landing_marker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_stroke_renderer.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_opacity.dart';

/// 궤적 그리기: 현재 영상 시각 > 그 시각 프레임 좌표 표본 > 보이는 구간(꼬리·페이드 아웃, TrajectoryVisibleRange) > 선 그리기
/// 가상 구간(#177)은 같은 선을 옅게, 하강까지 이은·착지까지 외삽한(#249) 궤적은 착지 자리 흰 원, 숨김 시각(장면 컷) 뒤는 그리지 않음
/// 흐름·정점은 선 위, 착지 효과는 끝이 착지일 때만 선이 사라진 뒤에도 끝날 때까지 (TrajectoryAccentTiming), 화면 밖 곡선은 캔버스 경계에서 잘림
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
    this.virtualSpans = const <TrajectoryVirtualSpan>[],
    this.visibleUntil,
    this.isExtrapolatedLandingReached = false,
    this.isLandingEnd = true,
    this.sampleCameraDistances,
  }) : _referenceWidthPixels = _videoReferenceWidthPixels,
       _strokeRenderer = TrajectoryStrokeRenderer(style),
       super(repaint: repaint);

  /// 정적 미리보기: 고정 포물선, 꼬리나 잔상이 있는 스타일은 머리가 날아가는 시각에 고정
  TrajectoryPainter.preview({required this.style})
    : curve = _previewCurve,
      readPosition = _readPreviewPosition,
      readIsPlaying = null,
      cameraMotion = null,
      virtualSpans = const <TrajectoryVirtualSpan>[],
      visibleUntil = null,
      isExtrapolatedLandingReached = false,
      isLandingEnd = true,
      sampleCameraDistances = null,
      isFullPathVisible =
          style.tail == TrajectoryTail.full &&
          style.streakLevel == TrajectoryEffectLevel.off &&
          style.headEffect == TrajectoryHeadEffect.none,
      _referenceWidthPixels = _previewReferenceWidthPixels,
      _strokeRenderer = TrajectoryStrokeRenderer(style);

  /// 보관함 칸 그림: 찍은 궤적 전체를 정적으로 한 번 그림 (카메라 움직임은 미리보기 장면인 0초 기준)
  TrajectoryPainter.thumbnail({
    required this.curve,
    required this.style,
    this.cameraMotion,
    this.virtualSpans = const <TrajectoryVirtualSpan>[],
    this.isExtrapolatedLandingReached = false,
    this.sampleCameraDistances,
  }) : visibleUntil = null,
       isLandingEnd = true,
       readPosition = _readThumbnailPosition,
       readIsPlaying = null,
       isFullPathVisible = true,
       _referenceWidthPixels = _previewReferenceWidthPixels,
       _strokeRenderer = TrajectoryStrokeRenderer(style);

  // thickness 기준 폭 (논리 픽셀): 영상 위, 작은 미리보기
  static const double _videoReferenceWidthPixels = 390;
  static const double _previewReferenceWidthPixels = 130;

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

  // 옅게 그릴 가상 구간 (#177), 이 시각부터 숨김 (null = 끝까지)
  final List<TrajectoryVirtualSpan> virtualSpans;
  final Duration? visibleUntil;

  // 물리 외삽 꼬리가 착지까지 닿음 (#249, 끝에 착지 자리 표시)
  final bool isExtrapolatedLandingReached;

  // 끝을 착지로 볼 수 있음 (BallFlight.isLandingEnd, false면 착지 효과 생략)
  final bool isLandingEnd;

  // 원근 입력: curve.samples와 같은 순서의 표본별 카메라 거리 (물리 궤적 3D 투영, 단위 무관)
  // null 또는 길이가 다르면 화면 경로 길이로 거리 추정 (TrajectoryDepth)
  final List<double>? sampleCameraDistances;

  final double _referenceWidthPixels;
  final TrajectoryStrokeRenderer _strokeRenderer;
  final TrajectoryVisiblePath _visiblePath = TrajectoryVisiblePath();
  final TrajectoryLandingMarker _landingMarker = TrajectoryLandingMarker();
  final TrajectoryAccentLayer _accentLayer = TrajectoryAccentLayer();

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
    final time = readPosition();
    final hiddenTime = visibleUntil;
    if (hiddenTime != null && time >= hiddenTime) {
      return;
    }
    final visibleRange = isFullPathVisible
        ? (start: 0.0, end: 1.0)
        : TrajectoryVisibleRange.at(curve: curve, style: style, time: time);
    final landingProgress = TrajectoryAccentTiming.landingProgressAt(
      curve,
      style.landingEffect,
      time,
      isLandingEnd: isLandingEnd,
    );
    if (visibleRange == null && landingProgress == null) {
      return;
    }
    final strokeWidthPixels =
        style.thickness * size.width / _referenceWidthPixels;
    // 화면 밖 구간은 잘라 냄 (선 굵기·지면 페이드 그림이 영역 밖으로 번지지 않게)
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    final samples = _samplesInFrameAt(time);
    if (visibleRange != null) {
      _drawLine(canvas, size, samples, visibleRange, time, strokeWidthPixels);
    } else {
      // 선은 다 사라짐: 착지 효과 위치만 계산
      _updateVisiblePath(samples, size, 1, 1);
    }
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

  /// 보이는 구간 선: 관측·가상 조각 > 흐름 > 정점 > 착지 자리
  void _drawLine(
    Canvas canvas,
    Size size,
    List<Offset> samples,
    ({double start, double end}) visibleRange,
    Duration time,
    double strokeWidthPixels,
  ) {
    final streakLengthPixels = isFullPathVisible
        ? 0.0
        : _streakLengthPixelsAt(time, size);
    final flyingHead =
        !isFullPathVisible && TrajectoryAccentTiming.isHeadFlying(curve, time)
        ? (curve: curve, time: time)
        : null;
    final segments = TrajectoryVirtualSegments.split(
      curve: curve,
      virtualSpans: virtualSpans,
      start: visibleRange.start,
      end: visibleRange.end,
    );
    // 관측·가상 조각을 시간순으로 그림 (머리 표식·잔상·머리 효과는 마지막 조각에만)
    for (final (index, segment) in segments.indexed) {
      final isHeadSegment = index == segments.length - 1;
      _updateVisiblePath(samples, size, segment.start, segment.end);
      _strokeRenderer.draw(
        canvas,
        _visiblePath,
        strokeWidthPixels: strokeWidthPixels,
        opacity: segment.isVirtual ? BsOpacity.virtualFlightSpan : 1,
        streakLengthPixels: isHeadSegment ? streakLengthPixels : 0,
        isHeadDrawn: isHeadSegment,
        flyingHead: isHeadSegment ? flyingHead : null,
      );
    }
    _drawLineAccents(canvas, visibleRange, time, strokeWidthPixels);
    // 착지 자리: 머리가 끝까지 온 뒤 (하강까지 이은 궤적, 착지까지 외삽한 궤적)
    if (visibleRange.end >= 1 &&
        (isExtrapolatedLandingReached ||
            TrajectoryVirtualSegments.hasLandingMarker(
              curve: curve,
              virtualSpans: virtualSpans,
            ))) {
      _landingMarker.draw(
        canvas,
        center: _visiblePath.screenSamples.last,
        strokeWidthPixels: strokeWidthPixels,
      );
    }
  }

  /// 선 위 강조: 흐름(마지막 조각 위), 정점 반짝임
  void _drawLineAccents(
    Canvas canvas,
    ({double start, double end}) visibleRange,
    Duration time,
    double strokeWidthPixels,
  ) {
    final flowPhase = style.isFlowEnabled
        ? TrajectoryAccentTiming.flowPhaseAt(curve, time)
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
      isGroundPath: curve.isPathFollowing,
      size: size,
      startProgress: startProgress,
      endProgress: endProgress,
      cameraDistances: sampleCameraDistances,
    );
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

  @override
  bool shouldRepaint(TrajectoryPainter oldDelegate) =>
      !identical(oldDelegate.curve, curve) ||
      oldDelegate.style != style ||
      oldDelegate.cameraMotion != cameraMotion ||
      oldDelegate.visibleUntil != visibleUntil ||
      oldDelegate.isExtrapolatedLandingReached !=
          isExtrapolatedLandingReached ||
      oldDelegate.isLandingEnd != isLandingEnd ||
      !identical(oldDelegate.sampleCameraDistances, sampleCameraDistances) ||
      !listEquals(oldDelegate.virtualSpans, virtualSpans) ||
      oldDelegate.isFullPathVisible != isFullPathVisible;
}
