import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_analysis_indicator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_auto_track_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_frame_number.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_guide_card.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_notice_toast.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_status_badge.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_transport_controls.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trim_controls.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 영상 위 겹침 (#414): 영상 위쪽 가장자리 안에 타구·상황 줄(가운데) > 프레임 번호(왼쪽)·원래 크기(오른쪽) > 후보 알림, 영상 아래 가운데에 알림·재생 조작
/// 영상이 비율대로 놓인 사각형 안에만 그려 검은 여백에 흩어지지 않음, 점을 끄는 동안에는 모두 숨김 (#362)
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

  static const String resetZoomLabel = '원래 크기';
  // 재생 조작 알약 높이 (버튼 터치 영역)
  static const double _transportControlsHeight = BsSizes.touchTarget;
  // 영상 모서리 겹침(프레임 번호·원래 크기·재생 조작)이 영상 가장자리에서 안쪽으로 떨어진 거리 (#427)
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

  Widget _buildOverlays(Rect videoRect, double areaHeight) {
    final double videoBottomInset =
        areaHeight - videoRect.bottom + BsSpacing.xs;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned.fromRect(
          rect: videoRect,
          child: Padding(
            padding: const EdgeInsets.all(_videoCornerInset),
            child: _buildCornerOverlays(),
          ),
        ),
        // 알림은 문구가 길어 영상 폭에 가두지 않고, 재생 조작 알약 위에 쌓음
        Positioned(
          left: 0,
          right: 0,
          bottom: videoBottomInset + _transportControlsHeight + BsSpacing.xs,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BsSpacing.screenEdge,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    EditorTrimToolRow(playback: playback),
                    const EditorNoticeToast(),
                    EditorAutoTrackLayer(playback: playback),
                  ],
                ),
              ),
              // 분석 진행·처음 안내: 자리를 차지하지 않고 영상 아래쪽에 겹침 (#414)
              const EditorAnalysisIndicator(),
              EditorGuideCard(playback: playback),
            ],
          ),
        ),
        // 타구·상황 줄: 영상 위쪽 가장자리, 칩은 영상 가운데 (선택 상황은 아이콘이 많아 영상 폭을 넘을 수 있음)
        Positioned(
          left: BsSpacing.sm,
          right: BsSpacing.sm,
          top: videoRect.top + BsSpacing.xs,
          child: EditorContextRow(playback: playback),
        ),
      ],
    );
  }

  Widget _buildCornerOverlays() {
    return Stack(
      children: <Widget>[
        // 타구·상황 줄 아래 한 줄: 프레임 번호 왼쪽, 원래 크기 오른쪽 > 후보 알림 가운데
        Padding(
          padding: const EdgeInsets.only(top: _belowContextRowInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: BsSizes.touchTarget,
                child: Stack(
                  children: <Widget>[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: EditorFrameNumber(playback: playback),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          EditorTrimToggleButton(playback: playback),
                          _buildResetZoomButton(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Center(child: EditorStatusBadge(playback: playback)),
            ],
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: EditorTransportControls(playback: playback),
        ),
      ],
    );
  }

  /// 원래 크기 버튼: 확대 상태에서만 나타남
  Widget _buildResetZoomButton() {
    return ValueListenableBuilder<CanvasZoom>(
      valueListenable: canvasZoom,
      builder: (BuildContext context, CanvasZoom zoom, Widget? button) {
        return AnimatedSwitcher(
          duration: BsMotion.fast,
          child: zoom.isZoomed ? button : const SizedBox.shrink(),
        );
      },
      child: BsIconButton(
        icon: Icons.zoom_in_map_rounded,
        semanticLabel: resetZoomLabel,
        onPressed: onResetZoomPressed,
      ),
    );
  }
}
