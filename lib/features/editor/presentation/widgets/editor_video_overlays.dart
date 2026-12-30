import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_target_editing.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_auto_track_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_notice_toast.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_single_point_hint.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_start_analysis_prompt.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_status_badge.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_visibility_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_sound_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_frame_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상 위 겹침 (#414): 영상 위쪽 가장자리 안에 타구·상황 줄(가운데) > 원래 크기(오른쪽) > 후보 알림, 영상 아래쪽에 알림
/// 영상이 비율대로 놓인 사각형 안에만 그려 검은 여백에 흩어지지 않음, 점을 끄는 동안에는 모두 숨김 (#362), 자르기 편집 중에는 화면에서 뺌
class EditorVideoOverlays extends StatelessWidget {
  const EditorVideoOverlays({
    super.key,
    required this.playback,
    required this.videoAspectRatio,
    required this.canvasZoom,
    required this.isPointDragging,
    required this.onResetZoomPressed,
  });

  final EditorPlayback playback;
  final double videoAspectRatio;
  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<bool> isPointDragging;
  final VoidCallback onResetZoomPressed;

  // 영상 모서리 겹침(원래 크기)이 영상 가장자리에서 안쪽으로 떨어진 거리 (#427)
  static const double _videoCornerInset = BsSpacing.sm;
  static const double _belowContextRowInset =
      BsSizes.editorVideoContextStripHeight + BsSpacing.xs;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: isPointDragging,
      builder: (BuildContext context, bool isDragging, Widget? overlays) =>
          IgnorePointer(
            ignoring: isDragging,
            child: AnimatedOpacity(
              opacity: isDragging ? 0 : 1,
              duration: BsMotion.resolve(context, BsMotion.fast),
              child: overlays,
            ),
          ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            _buildOverlays(
              context,
              _toVideoRect(constraints.biggest),
              constraints.maxHeight,
            ),
      ),
    );
  }

  /// 영역 안에 비율 유지 최대 크기로 가운데 놓인 영상 사각형 (EditorVideoCanvas 와 같은 배치)
  Rect _toVideoRect(Size areaSize) {
    final double videoWidth = math.min(
      areaSize.width,
      areaSize.height * videoAspectRatio,
    );
    final Size videoSize = Size(videoWidth, videoWidth / videoAspectRatio);
    return Alignment.center.inscribe(videoSize, Offset.zero & areaSize);
  }

  Widget _buildOverlays(
    BuildContext context,
    Rect videoRect,
    double areaHeight,
  ) {
    final double videoBottomInset =
        areaHeight - videoRect.bottom + BsSpacing.xs;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned.fromRect(
          rect: videoRect,
          child: Padding(
            padding: const EdgeInsets.all(_videoCornerInset),
            child: _buildCornerOverlays(context),
          ),
        ),
        _buildBottomOverlays(context, videoRect, videoBottomInset),
        _buildTopNotice(videoRect),
        // 타구·상황 줄: 기본은 영상 위쪽, 확대하면 영역 맨 위, 칩은 영상 가운데 (선택 상황은 아이콘이 많아 영상 폭을 넘을 수 있음)
        ValueListenableBuilder<CanvasZoom>(
          valueListenable: canvasZoom,
          child: EditorContextRow(playback: playback),
          builder: (context, zoom, row) {
            // 확대 중에는 위쪽 여백을 먼저 쓰고, 여백이 좁으면 손잡이에 터치 우선권을 줌
            final double top =
                (zoom.isZoomed ? 0 : videoRect.top) + BsSpacing.xs;
            return Positioned(
              left: BsSpacing.sm,
              right: BsSpacing.sm,
              top: top,
              child: _HandlePriority(
                hitsHandle: (position) =>
                    zoom.isZoomed &&
                    _isHandleHit(context, zoom, videoRect, position),
                child: row!,
              ),
            );
          },
        ),
      ],
    );
  }

  /// 영상 아래쪽: 알림은 문구가 길어 영상 폭에 가두지 않고 쌓음
  Widget _buildBottomOverlays(
    BuildContext context,
    Rect videoRect,
    double videoBottomInset,
  ) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: videoBottomInset,
      // 안내·알림에 가려진 착지·점 손잡이는 손잡이 우선 (#648)
      child: _HandlePriority(
        hitsHandle: (Offset position) => _isHandleHit(
          context,
          canvasZoom.value,
          videoRect,
          position,
          // 아래 겹침은 착지 점을 놓치지 않게 캔버스와 같은 반경
          hitRadius: BsSizes.handleHitRadius,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // 소리(왼쪽)·선 보이기(오른쪽) 버튼: 알림이 뜨면 그 위로 밀림
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
              child: Row(
                children: <Widget>[
                  const EditorSoundButton(),
                  EditorFrameButton(videoAspectRatio: videoAspectRatio),
                  const Spacer(),
                  const EditorTrajectoryVisibilityButton(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: BsSpacing.screenEdge,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const EditorNoticeToast(),
                  EditorAutoTrackLayer(playback: playback),
                ],
              ),
            ),
            // 분석 전 영상: 장면 아래쪽에 '분석 시작'
            EditorStartAnalysisPrompt(playback: playback),
            // 점 1개 안내: 큰 글자에서만 여기에 화면 폭으로
            EditorSinglePointHint(
              canvasZoom: canvasZoom,
              position: playback.position,
              isPlaying: playback.isPlaying,
              isDocked: true,
            ),
          ],
        ),
      ),
    );
  }

  /// 위쪽 알림: 아래쪽 점을 가리지 않도록 타구·상황 줄 아래
  Widget _buildTopNotice(Rect videoRect) {
    return Positioned(
      left: BsSpacing.screenEdge,
      right: BsSpacing.screenEdge,
      top: videoRect.top + BsSizes.touchTarget + BsSpacing.md,
      child: const EditorNoticeToast(isAtTop: true),
    );
  }

  /// 줄과 겹친 점 중심만 양보해 바로 옆 버튼은 계속 누를 수 있게 함
  bool _isHandleHit(
    BuildContext context,
    CanvasZoom zoom,
    Rect video,
    Offset position, {
    double hitRadius = BsSizes.handleBracketHalfExtent,
  }) {
    if (!video.contains(position) || playback.isPlaying.value) return false;
    final EditorState state = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(editorProvider);
    if (!state.isTrajectoryVisible) return false;
    final bool isTarget = EditorTargetEditing.isActive(state);
    final flight = state.selectedFlight;
    if (!isTarget && flight == null) return false;
    final CanvasViewTransform transform = CanvasViewTransform(
      viewportSize: video.size,
      zoom: zoom,
      isMirrored: state.isMirrored,
    );
    final time = playback.position.value;
    return transform.findNearestPointIndex(
          points: transform.toHandlePoints(
            isTarget
                ? EditorTargetEditing.handlePointsAt(state, time)
                : flight!.pointsInFrameAt(time),
            landingIndex: isTarget ? 0 : flight!.landingIndex,
            edgeMarginPixels: BsSizes.handleHitRadius,
          ),
          viewportPosition: position - video.topLeft,
          hitRadius: hitRadius,
          hasHandle: isTarget ? null : flight!.hasPointHandle,
        ) !=
        null;
  }

  /// 타구·상황 줄 아래 한 줄: 원래 크기(오른쪽) > 후보 알림(가운데)
  Widget _buildCornerOverlays(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: _belowContextRowInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: BsSizes.touchTarget,
            child: Align(
              alignment: Alignment.centerRight,
              child: _buildResetZoomButton(context),
            ),
          ),
          Center(child: EditorStatusBadge(playback: playback)),
        ],
      ),
    );
  }

  /// 원래 크기 버튼: 확대 상태에서만 나타남
  Widget _buildResetZoomButton(BuildContext context) {
    return ValueListenableBuilder<CanvasZoom>(
      valueListenable: canvasZoom,
      builder: (BuildContext context, CanvasZoom zoom, Widget? button) {
        return AnimatedSwitcher(
          duration: BsMotion.resolve(context, BsMotion.fast),
          child: zoom.isZoomed ? button : const SizedBox.shrink(),
        );
      },
      child: BsIconButton(
        icon: Icons.zoom_in_map_rounded,
        semanticLabel: AppLocalizations.of(context).editorResetZoom,
        onPressed: onResetZoomPressed,
      ),
    );
  }
}

// 제스처 경쟁이 시작되기 전에 점 위 입력을 아래 영상으로 전달
class _HandlePriority extends SingleChildRenderObjectWidget {
  const _HandlePriority({required this.hitsHandle, required super.child});

  final bool Function(Offset) hitsHandle;

  @override
  _HandlePriorityBox createRenderObject(BuildContext context) =>
      _HandlePriorityBox(hitsHandle);

  @override
  void updateRenderObject(
    BuildContext context,
    _HandlePriorityBox renderObject,
  ) {
    renderObject.hitsHandle = hitsHandle;
  }
}

class _HandlePriorityBox extends RenderProxyBox {
  _HandlePriorityBox(this.hitsHandle);

  bool Function(Offset) hitsHandle;

  // hitsHandle 에는 겹침 Stack 좌표를 넘김 (Positioned 바로 아래에서만 사용)
  @override
  hitTest(BoxHitTestResult hitPath, {required Offset position}) =>
      !hitsHandle(position + (parentData! as BoxParentData).offset) &&
      super.hitTest(hitPath, position: position);
}
