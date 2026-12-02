import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_reveal_controller.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_canvas_gesture_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_debug_analysis_overlay.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_guide_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_layer.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';

/// 영상 캔버스: 비율 유지 최대 크기, 영상 > 안내선 > 궤적 > 점 손잡이 순서로 겹침
/// 확대·이동과 좌우 반전은 네 층을 함께 변환, 터치는 맨 위 제스처 층이 뷰포트 좌표로 받음
/// 점 손잡이는 편집 동작 중에만 표시, 디버그 모드는 손잡이 상시 + 분석 판단값 패널
class EditorVideoCanvas extends ConsumerStatefulWidget {
  const EditorVideoCanvas({
    super.key,
    required this.playback,
    required this.video,
    required this.videoAspectRatio,
    required this.canvasZoom,
  });

  final EditorPlayback playback;
  final Widget video;
  final double videoAspectRatio;
  final ValueNotifier<CanvasZoom> canvasZoom;

  @override
  ConsumerState<EditorVideoCanvas> createState() => _EditorVideoCanvasState();
}

class _EditorVideoCanvasState extends ConsumerState<EditorVideoCanvas> {
  // 가로 배율: 1 원본, -1 좌우 반전
  static const double _originalScaleX = 1;
  static const double _mirroredScaleX = -1;

  final ValueNotifier<bool> _isPointDragging = ValueNotifier<bool>(false);
  final PointHandleRevealController _handleReveal =
      PointHandleRevealController();

  @override
  void initState() {
    super.initState();
    // 디버그 모드 > 손잡이 상시 표시 (빌드 밖에서 반영)
    ref.listenManual<bool>(
      isDebugModeEnabledProvider,
      (_, bool isDebugModeEnabled) =>
          _handleReveal.isAlwaysVisible = isDebugModeEnabled,
      fireImmediately: true,
    );
    // 점 선택·추가 > 손잡이 꺼내기 (재생 탭의 점 찍기·이전·다음 점도 손잡이로 보이게)
    ref.listenManual<int?>(
      editorProvider.select((EditorState state) => state.selectedPointIndex),
      (_, int? selectedPointIndex) {
        if (selectedPointIndex != null) _handleReveal.reveal();
      },
    );
  }

  @override
  void dispose() {
    _isPointDragging.dispose();
    _handleReveal.dispose();
    super.dispose();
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(BsRadius.md),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              _buildZoomedLayers(isMirrored),
              // 웹: HTML 영상 위에서도 Flutter가 터치를 받게 함
              PointerInterceptor(
                intercepting: kIsWeb,
                child: EditorCanvasGestureLayer(
                  playback: widget.playback,
                  canvasZoom: widget.canvasZoom,
                  isPointDragging: _isPointDragging,
                  handleReveal: _handleReveal,
                ),
              ),
              if (isDebugModeEnabled) const EditorDebugAnalysisOverlay(),
            ],
          ),
        ),
      ),
    );
  }

  /// 확대·이동(바깥) > 좌우 반전(안쪽) 순서로 변환한 층 묶음
  Widget _buildZoomedLayers(bool isMirrored) {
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
        duration: BsMotion.normal,
        curve: BsMotion.curve,
        builder: (BuildContext context, double scaleX, Widget? child) {
          return Transform.scale(scaleX: scaleX, child: child);
        },
        child: _buildFlippedLayers(),
      ),
    );
  }

  Widget _buildFlippedLayers() {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        widget.video,
        _buildPausedOnlyLayer(
          EditorTrajectoryGuideLayer(canvasZoom: widget.canvasZoom),
        ),
        EditorTrajectoryLayer(
          position: widget.playback.position,
          isPlaying: widget.playback.isPlaying,
          videoDuration: widget.playback.videoDuration,
        ),
        _buildPausedOnlyLayer(
          EditorPointHandleLayer(
            canvasZoom: widget.canvasZoom,
            isPointDragging: _isPointDragging,
          ),
          isRevealed: _handleReveal,
        ),
      ],
    );
  }

  /// 편집용 층: 재생 중 숨김, isRevealed가 있으면 그 값이 false일 때도 숨김
  Widget _buildPausedOnlyLayer(
    Widget layer, {
    ValueListenable<bool>? isRevealed,
  }) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable?>[
        widget.playback.isPlaying,
        isRevealed,
      ]),
      builder: (BuildContext context, Widget? layer) {
        final bool isVisible =
            !widget.playback.isPlaying.value && (isRevealed?.value ?? true);
        return AnimatedOpacity(
          opacity: isVisible ? 1 : 0,
          duration: BsMotion.fast,
          child: layer,
        );
      },
      child: layer,
    );
  }
}
