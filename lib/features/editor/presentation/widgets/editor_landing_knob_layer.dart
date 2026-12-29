import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_trim_editing.dart';
import 'package:ballpen_shot/features/editor/application/landing_guide_notifier.dart';
import 'package:ballpen_shot/features/editor/application/landing_knob.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_landing_knob_geometry.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_landing_knob_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 착지 손잡이 층: 멈췄을 때만 착지점 아래 손잡이, 처음 한 번은 선 잔상이 움직이며 안내
/// 터치는 EditorCanvasGestureLayer가 받음 (LandingKnob 같은 계산). 저장 영상에는 그려지지 않음
class EditorLandingKnobLayer extends ConsumerStatefulWidget {
  const EditorLandingKnobLayer({
    super.key,
    required this.playback,
    required this.canvasZoom,
    required this.isPointDragging,
  });

  final EditorPlayback playback;
  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<bool> isPointDragging;

  @override
  ConsumerState<EditorLandingKnobLayer> createState() =>
      _EditorLandingKnobLayerState();
}

class _EditorLandingKnobLayerState extends ConsumerState<EditorLandingKnobLayer>
    with TickerProviderStateMixin {
  // 안내에서 선 끝이 살짝 옮겨 가는 거리, 잠시 안 쓴 손잡이의 옅기
  static const double _ghostReach = 44;
  static const double _idleOpacity = 0.45;

  late final AnimationController _guide = AnimationController(
    vsync: this,
    duration: BsMotion.landingGuidePeriod,
  );
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: BsMotion.pressDown,
    reverseDuration: BsMotion.pressRelease,
  );
  late final AnimationController _done = AnimationController(
    vsync: this,
    duration: BsMotion.landingDoneHold,
  );
  Timer? _idleTimer;
  bool _isIdle = false;
  // 착지점 > 손잡이 거리 (끄는 동안 고정해 손잡이가 옆으로 튀지 않음)
  Offset _knobOffset = Offset.zero;
  bool _hasClosedSheet = false;
  // 선이 안 바뀌기를 기다리는 장면 (선 끝 시각, 재생 가능 구간 끝)
  (Duration, Duration)? _settlingScene;
  Timer? _settleTimer;
  bool _isSceneSettled = false;
  // 완성 선 장면을 보여 준 기준: 선 끝 시각, 재생 가능 구간 끝 (자동 자르기가 바꾸면 다시 이동)
  (Duration, Duration)? _shownLineScene;
  // 끌기 시작 때의 착지점 저장 좌표 (옮겼는지 판정)
  Offset? _positionBeforeDrag;

  @override
  void initState() {
    super.initState();
    widget.isPointDragging.addListener(_onDraggingChanged);
    _done.addStatusListener((AnimationStatus status) {
      if (status.isCompleted) setState(_done.reset);
    });
    _restartIdleTimer();
  }

  @override
  void dispose() {
    widget.isPointDragging.removeListener(_onDraggingChanged);
    _idleTimer?.cancel();
    _settleTimer?.cancel();
    _guide.dispose();
    _press.dispose();
    _done.dispose();
    super.dispose();
  }

  void _restartIdleTimer() {
    _idleTimer?.cancel();
    _isIdle = false;
    _idleTimer = Timer(BsMotion.landingKnobIdle, () {
      if (mounted) setState(() => _isIdle = true);
    });
  }

  /// 고른 타구의 착지점 저장 좌표
  Offset? _landingStoredPosition() {
    final EditorState state = ref.read(editorProvider);
    final BallFlight? flight = state.selectedFlight;
    final int? landingIndex = flight?.landingIndex;
    return landingIndex == null ? null : flight!.points[landingIndex].position;
  }

  /// 안내는 옵션 시트를 접은 큰 영상에서 시작 (한 번만: 다시 연 시트는 그대로 둠)
  void _closeSheetOnce() {
    if (_hasClosedSheet) return;
    _hasClosedSheet = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(editorProvider.notifier).closeOptionSheet();
    });
  }

  /// 선 장면이 바뀔 때마다 다시 기다림 > 안정되면 안내 시작
  void _trackScene((Duration, Duration) scene) {
    if (_settlingScene == scene) return;
    _settlingScene = scene;
    _isSceneSettled = false;
    _settleTimer?.cancel();
    _settleTimer = Timer(BsMotion.landingGuideSettle, () {
      if (mounted) setState(() => _isSceneSettled = true);
    });
  }

  /// 안내는 선이 다 그려진 장면에서 시작 (장면 기준마다 한 번: 그 뒤 사용자가 옮긴 시각은 그대로)
  void _showCompleteLineOnce(BallFlight flight) {
    final (Duration, Duration) scene = (
      flight.points.last.time,
      widget.playback.playableEnd,
    );
    if (_shownLineScene == scene ||
        widget.playback.videoDuration <= Duration.zero) {
      return;
    }
    _shownLineScene = scene;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.playback.isPlaying.value) return;
      if (!widget.playback.isLineComplete(flight)) {
        widget.playback.showCompleteLine(flight);
      }
    });
  }

  /// 끌기 시작·끝: 눌림 표시, 착지점이 옮겨졌으면 확인 표시 + 안내 끝
  void _onDraggingChanged() {
    final bool isDragging = widget.isPointDragging.value;
    if (isDragging) {
      _positionBeforeDrag = _landingStoredPosition();
      _press.forward();
    } else {
      _press.reverse();
      final bool hasMovedLanding =
          _positionBeforeDrag != null &&
          _positionBeforeDrag != _landingStoredPosition();
      if (hasMovedLanding && ref.read(landingGuideProvider)) {
        ref.read(landingGuideProvider.notifier).finish();
        _done.forward(from: 0);
      }
    }
    setState(_restartIdleTimer);
  }

  @override
  Widget build(BuildContext context) {
    final int? flightIndex = ref.watch(landingKnobFlightIndexProvider);
    final bool isGuideActive = ref.watch(landingGuideProvider);
    if (flightIndex == null) return const SizedBox.shrink();
    final (
      BallFlight flight,
      bool isMirrored,
      Offset? target,
      int? selected,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) => (
          state.flights[flightIndex],
          state.isMirrored,
          state.flights[flightIndex].targetPosition,
          state.selectedPointIndex,
        ),
      ),
    );
    final bool isReduced = BsMotion.isReduced(context);
    // 자른 구간이 바뀌면 다시 그려 장면 기준을 다시 봄
    ref.watch(editorPlayableRangeProvider);
    if (isGuideActive) {
      _trackScene((flight.points.last.time, widget.playback.playableEnd));
      // 기다리는 중에도 손잡이 자리를 잡아 끌면 바로 보임
      if (!_isSceneSettled && !widget.isPointDragging.value) {
        return const SizedBox.shrink();
      }
      _closeSheetOnce();
      _showCompleteLineOnce(flight);
    }
    if (isGuideActive && !isReduced) {
      if (!_guide.isAnimating) _guide.repeat();
    } else if (_guide.isAnimating) {
      _guide.stop();
    }
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[
          widget.playback.isPlaying,
          widget.playback.position,
          widget.canvasZoom,
          widget.isPointDragging,
          _guide,
          _press,
          _done,
        ]),
        builder: (BuildContext context, Widget? child) => LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // 재생 중·선이 덜 그려진 시각에는 숨김, 착지가 아닌 점을 끄는 동안에도 숨김
            final bool isOtherPointDragging =
                widget.isPointDragging.value && selected != flight.landingIndex;
            final bool isLineMissing =
                !widget.isPointDragging.value &&
                !widget.playback.isLineComplete(flight);
            if (widget.playback.isPlaying.value ||
                isOtherPointDragging ||
                isLineMissing) {
              return const SizedBox.shrink();
            }
            return _buildKnob(
              context,
              flight,
              CanvasViewTransform(
                viewportSize: constraints.biggest,
                zoom: widget.canvasZoom.value,
                isMirrored: isMirrored,
              ),
              target,
              isGuideActive: isGuideActive,
              isReduced: isReduced,
            );
          },
        ),
      ),
    );
  }

  Widget _buildKnob(
    BuildContext context,
    BallFlight flight,
    CanvasViewTransform transform,
    Offset? target, {
    required bool isGuideActive,
    required bool isReduced,
  }) {
    final Duration time = widget.playback.position.value;
    final Offset point = LandingKnobGeometry.toPointPosition(
      flight,
      transform,
      time,
    );
    final bool isDragging = widget.isPointDragging.value;
    if (!isDragging) {
      _knobOffset =
          LandingKnobGeometry.toKnobCenter(flight, transform, time) - point;
    }
    final Offset knob = point + _knobOffset;
    final bool isGuideShown = isGuideActive && !isDragging;
    final bool isFaded =
        _isIdle && !isGuideActive && !isDragging && !_done.isAnimating;
    final AppLocalizations texts = AppLocalizations.of(context);
    return AnimatedOpacity(
      opacity: isFaded ? _idleOpacity : 1,
      duration: BsMotion.resolve(context, BsMotion.enter),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CustomPaint(
            painter: EditorLandingKnobPainter(
              point: point,
              knob: knob,
              ghost: isGuideShown
                  ? _toGhost(flight, transform, time, point, target, isReduced)
                  : const <Offset>[],
              guidePhase: isGuideShown && !isReduced ? _guide.value : null,
              press: _press.value,
              done: _done.isAnimating ? _done.value : null,
              diameter: LandingKnobGeometry.toDiameter(transform.viewportSize),
            ),
          ),
          Positioned.fromRect(
            rect: Rect.fromCircle(
              center: knob,
              radius: LandingKnobGeometry.toHitRadius(transform.viewportSize),
            ),
            child: Semantics(
              label: texts.editorLandingKnobLabel,
              button: true,
              child: const SizedBox.expand(),
            ),
          ),
          if (isGuideShown) _buildCaption(texts, knob, transform.viewportSize),
        ],
      ),
    );
  }

  /// 안내 글 한 줄: 손잡이 아래, 자리가 없으면 위
  Widget _buildCaption(AppLocalizations texts, Offset knob, Size viewport) {
    const double width = 200;
    const double height = 24;
    const double reach = BsSizes.landingKnobDiameter / 2 + BsSpacing.sm;
    final bool isAbove = knob.dy + reach + height > viewport.height;
    return Positioned(
      left: (knob.dx - width / 2).clamp(0, math.max(0, viewport.width - width)),
      top: isAbove ? knob.dy - reach - height : knob.dy + reach,
      width: width,
      child: Text(
        texts.editorLandingGuide,
        textAlign: TextAlign.center,
        style: BsTypography.body.copyWith(
          fontWeight: FontWeight.w700,
          shadows: BsTypography.onVideoShadows,
        ),
      ),
    );
  }

  /// 선 표본 > 착지 쪽이 타깃(없으면 화면 가운데 위) 쪽으로 살짝 옮겨 간 잔상 (선 모양 유지)
  List<Offset> _toGhost(
    BallFlight flight,
    CanvasViewTransform transform,
    Duration time,
    Offset point,
    Offset? target,
    bool isReduced,
  ) {
    final List<Offset> samples = flight.cameraMotion == null
        ? flight.curve.samples
        : flight.curveSamplesInFrameAt(time);
    final Offset goal = target != null
        ? transform.toViewportPosition(target)
        : Offset(transform.viewportSize.width / 2, point.dy - _ghostReach / 2);
    final Offset toGoal = goal - point;
    if (samples.length < 2 || toGoal.distance < 1) return const <Offset>[];
    // 갔다 돌아옴 (동작 줄이기는 다 간 자리에 멈춤)
    final double travel = isReduced
        ? 1
        : BsMotion.curve.transform(math.sin(_guide.value * math.pi).abs());
    final Offset shift =
        toGoal /
        toGoal.distance *
        math.min(_ghostReach, toGoal.distance) *
        travel;
    return <Offset>[
      for (int index = 0; index < samples.length; index++)
        transform.toViewportPosition(samples[index]) +
            shift * math.pow(index / (samples.length - 1), 2).toDouble(),
    ];
  }
}
