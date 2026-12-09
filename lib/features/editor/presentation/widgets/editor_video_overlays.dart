import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_auto_track_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_frame_number.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_notice_toast.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_status_badge.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 영상 영역 위 겹침: 위 타구·상황 줄(#407), 그 아래 프레임 번호·후보 알림·원래 크기, 아래 알림, 가운데는 비움
/// 점을 끄는 동안에는 모두 숨김 (#362)
class EditorVideoOverlays extends StatelessWidget {
  const EditorVideoOverlays({
    super.key,
    required this.playback,
    required this.canvasZoom,
    required this.isPointDragging,
    required this.onResetZoomPressed,
  });

  final EditorPlayback playback;
  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<bool> isPointDragging;
  final VoidCallback onResetZoomPressed;

  static const String resetZoomLabel = '원래 크기';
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
      child: _buildOverlays(),
    );
  }

  Widget _buildOverlays() {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: BsSpacing.screenEdge,
          ),
          child: _buildCornerOverlays(),
        ),
        // 알약 안쪽 줄이 화면 가장자리 여백(16)에 시작하도록 알약만 8 안쪽에서 시작
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.sm),
          child: Align(
            alignment: Alignment.topCenter,
            child: EditorContextRow(playback: playback),
          ),
        ),
      ],
    );
  }

  Widget _buildCornerOverlays() {
    return Stack(
      children: <Widget>[
        // 타구·상황 줄 아래부터 (줄이 가득 찬 상황에서도 겹치지 않음)
        Padding(
          padding: const EdgeInsets.only(top: _belowContextRowInset),
          child: Stack(
            children: <Widget>[
              Align(
                alignment: Alignment.topLeft,
                child: EditorFrameNumber(playback: playback),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: EditorStatusBadge(playback: playback),
              ),
              Align(
                alignment: Alignment.topRight,
                child: _buildResetZoomButton(),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const EditorNoticeToast(),
              EditorAutoTrackLayer(playback: playback),
            ],
          ),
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
