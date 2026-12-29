import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/flight_landing_completion_runner.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_bounce_handle.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_canvas_gesture_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_debug_analysis_overlay.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_debug_track_overlay.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_frame_viewfinder.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_landing_tether.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_landing_knob_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_remove_badge.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_single_point_hint.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_size_reporter.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_guide_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_layer.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/components/bs_loupe.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';

/// 영상 캔버스: 영상 영역 안에 비율 유지 최대 크기(가운데), 영상 > 안내선 > 궤적 > 점 손잡이 > 끌기 확대경 > 착지 점선 > 점 삭제(X) 순서로 겹침
/// 끌기 확대경은 영상만 확대 (선·손잡이 제외), 웹은 영상 요소를 두 번 그릴 수 없어 없음
/// 확대·이동과 좌우 반전은 영상과 위 층을 함께 변환, 터치는 맨 위 제스처 층이 뷰포트 좌표로 받음
/// 점 손잡이는 선택한 타구에만 표시 (선택 없으면 없음), 선 숨기기 중에는 안내선·궤적·손잡이 모두 숨김
/// 디버그 모드는 추적 점·예측 창 층과 분석 판단값 패널
class EditorVideoCanvas extends ConsumerStatefulWidget {
  const EditorVideoCanvas({
    super.key,
    required this.playback,
    required this.video,
    required this.videoAspectRatio,
    required this.canvasZoom,
    required this.isPointDragging,
    this.onEmptySpaceTapped,
  });

  final EditorPlayback playback;
  final Widget video;
  final double videoAspectRatio;
  final ValueNotifier<CanvasZoom> canvasZoom;
  // 점 끄는 중 (영상 밖 겹침과 공유)
  final ValueNotifier<bool> isPointDragging;
  // 제스처 층으로 그대로 전달 (EditorCanvasGestureLayer 참고)
  final EmptyVideoTapHandler? onEmptySpaceTapped;

  @override
  ConsumerState<EditorVideoCanvas> createState() => _EditorVideoCanvasState();
}

class _EditorVideoCanvasState extends ConsumerState<EditorVideoCanvas> {
  // 가로 배율: 1 원본, -1 좌우 반전
  static const double _originalScaleX = 1;
  static const double _mirroredScaleX = -1;

  final ValueNotifier<Offset?> _dragFocalPoint = ValueNotifier<Offset?>(null);
  // 직전 뷰포트 폭 (바뀌면 확대 이동을 같은 비율로)
  double? _viewportWidth;
  late final FlightLandingCompletionRunner _landingCompletion =
      FlightLandingCompletionRunner(
        readFlights: () => ref.read(editorProvider).flights,
        applyCompletedFlight: (BallFlight before, BallFlight after) => ref
            .read(editorProvider.notifier)
            .applyCompletedFlight(before, after),
        isEditingByHand: () => widget.isPointDragging.value,
      );

  @override
  void initState() {
    super.initState();
    // 타구 목록이 바뀌면 공중에서 끝난 타구를 착지까지 자동 완성 (#326, 영상 비율을 아는 이 화면에서 연결)
    ref.listenManual<List<BallFlight>>(
      editorProvider.select((EditorState state) => state.flights),
      (List<BallFlight>? previous, List<BallFlight> flights) =>
          _landingCompletion.requestCompletion(
            flights,
            videoAspectRatio: widget.videoAspectRatio,
          ),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _landingCompletion.dispose();
    _dragFocalPoint.dispose();
    super.dispose();
  }

  /// 영상 영역이 줄거나 늘면(옵션 시트) 확대해 보던 장면 유지
  void _onViewportResized(Size viewportSize) {
    final double? previousWidth = _viewportWidth;
    _viewportWidth = viewportSize.width;
    final CanvasZoom zoom = widget.canvasZoom.value;
    if (previousWidth == null || previousWidth == 0 || !zoom.isZoomed) return;
    widget.canvasZoom.value = zoom.resizedBy(
      viewportSize.width / previousWidth,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isMirrored = ref.watch(
      editorProvider.select((EditorState state) => state.isMirrored),
    );
    final bool isDebugModeEnabled = ref.watch(isDebugModeEnabledProvider);
    return Center(
      child: AspectRatio(
        aspectRatio: widget.videoAspectRatio,
        child: EditorSizeReporter(
          onSizeChanged: _onViewportResized,
          child: _buildViewport(isMirrored, isDebugModeEnabled),
        ),
      ),
    );
  }

  /// 뷰포트: 변환한 영상 층 > 안내 > 확대경 > 제스처 층 > 착지 손잡이 > 착지 점선 > 점 삭제(X) (영상 틀 밖은 잘라냄)
  Widget _buildViewport(bool isMirrored, bool isDebugModeEnabled) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.sm),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _buildZoomedLayers(
            isMirrored,
            _buildFlippedLayers(isDebugModeEnabled),
          ),
          // 점 1개 안내: 확대·반전 밖 (글자가 뒤집히지 않게), 끄는 동안 숨김
          ValueListenableBuilder<bool>(
            valueListenable: widget.isPointDragging,
            builder: (BuildContext context, bool isDragging, Widget? hint) =>
                Visibility(visible: !isDragging, child: hint!),
            child: EditorSinglePointHint(
              canvasZoom: widget.canvasZoom,
              position: widget.playback.position,
              isPlaying: widget.playback.isPlaying,
            ),
          ),
          // 끌기 확대경: 영상만 같은 확대·반전으로 다시 그려 뷰포트 좌표 초점으로 확대
          if (!kIsWeb)
            BsLoupe(
              focalPoint: _dragFocalPoint,
              scene: _buildZoomedLayers(isMirrored, widget.video),
            ),
          // 웹: HTML 영상 위에서도 Flutter가 터치를 받게 함
          PointerInterceptor(
            intercepting: kIsWeb,
            child: EditorCanvasGestureLayer(
              playback: widget.playback,
              canvasZoom: widget.canvasZoom,
              isPointDragging: widget.isPointDragging,
              dragFocalPoint: _dragFocalPoint,
              onEmptySpaceTapped: widget.onEmptySpaceTapped,
              videoAspectRatio: widget.videoAspectRatio,
            ),
          ),
          // 저장 화면 비율: 점 편집 층 위, 손잡이만 터치를 가짐
          ValueListenableBuilder<bool>(
            valueListenable: widget.isPointDragging,
            builder: (BuildContext context, bool isDragging, Widget? frame) =>
                Visibility(visible: !isDragging, child: frame!),
            child: EditorFrameViewfinder(canvasZoom: widget.canvasZoom),
          ),
          // 착지 손잡이·처음 안내: 확대·반전 밖에서 뷰포트 좌표로 (저장 영상에는 안 들어감)
          EditorLandingKnobLayer(
            playback: widget.playback,
            canvasZoom: widget.canvasZoom,
            isPointDragging: widget.isPointDragging,
          ),
          EditorLandingTether(
            dragFocalPoint: _dragFocalPoint,
            canvasZoom: widget.canvasZoom,
            position: widget.playback.position,
          ),
          // 착지 뒤 튐의 멈춘 자리 손잡이
          EditorBounceHandle(
            playback: widget.playback,
            canvasZoom: widget.canvasZoom,
            isPointDragging: widget.isPointDragging,
          ),
          EditorPointRemoveBadge(
            playback: widget.playback,
            canvasZoom: widget.canvasZoom,
            isPointDragging: widget.isPointDragging,
          ),
          if (isDebugModeEnabled) const EditorDebugAnalysisOverlay(),
        ],
      ),
    );
  }

  /// 확대·이동(바깥) > 좌우 반전(안쪽) 순서로 변환
  Widget _buildZoomedLayers(bool isMirrored, Widget content) {
    return ValueListenableBuilder<CanvasZoom>(
      valueListenable: widget.canvasZoom,
      builder: (BuildContext context, CanvasZoom zoom, Widget? layers) {
        return Transform.translate(
          offset: zoom.translation,
          child: Transform.scale(
            scale: zoom.scale,
            alignment: Alignment.topLeft,
            child: layers,
          ),
        );
      },
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(
          end: isMirrored ? _mirroredScaleX : _originalScaleX,
        ),
        duration: BsMotion.resolve(context, BsMotion.normal),
        curve: BsMotion.curve,
        builder: (BuildContext context, double scaleX, Widget? child) {
          return Transform.scale(scaleX: scaleX, child: child);
        },
        child: content,
      ),
    );
  }

  Widget _buildFlippedLayers(bool isDebugModeEnabled) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        widget.video,
        _buildTrajectoryLayers(),
        if (isDebugModeEnabled) const EditorDebugTrackOverlay(),
      ],
    );
  }

  /// 안내선 > 궤적 > 점 손잡이 (선 숨기기 중에는 바로 숨김, 상태·크기는 유지)
  Widget _buildTrajectoryLayers() {
    final bool isTrajectoryVisible = ref.watch(
      editorProvider.select((EditorState state) => state.isTrajectoryVisible),
    );
    return Visibility(
      visible: isTrajectoryVisible,
      maintainState: true,
      maintainAnimation: true,
      maintainSize: true,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _buildPausedOnlyLayer(
            EditorTrajectoryGuideLayer(
              canvasZoom: widget.canvasZoom,
              position: widget.playback.position,
            ),
          ),
          EditorTrajectoryLayer(
            position: widget.playback.position,
            isPlaying: widget.playback.isPlaying,
            videoDuration: widget.playback.videoDuration,
            isPointDragging: widget.isPointDragging,
            readIsShowingCompleteLine: () =>
                widget.playback.isShowingCompleteLine,
          ),
          _buildPausedOnlyLayer(
            EditorPointHandleLayer(
              canvasZoom: widget.canvasZoom,
              isPointDragging: widget.isPointDragging,
              position: widget.playback.position,
            ),
          ),
        ],
      ),
    );
  }

  /// 편집용 층: 재생 중 숨김
  Widget _buildPausedOnlyLayer(Widget layer) {
    return ListenableBuilder(
      listenable: widget.playback.isPlaying,
      builder: (BuildContext context, Widget? layer) {
        return AnimatedOpacity(
          opacity: widget.playback.isPlaying.value ? 0 : 1,
          duration: BsMotion.resolve(context, BsMotion.fast),
          child: layer,
        );
      },
      child: layer,
    );
  }
}
