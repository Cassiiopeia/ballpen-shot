import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_analysis_indicator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_auto_track_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_notice_toast.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_status_badge.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 영상 영역 위 겹침: 잠깐 뜨는 것만 (위: 분석 표시·상태 알림·원래 크기, 아래: 알림), 가운데는 비움
class EditorVideoOverlays extends StatelessWidget {
  const EditorVideoOverlays({
    super.key,
    required this.playback,
    required this.canvasZoom,
    required this.onResetZoomPressed,
  });

  final EditorPlayback playback;
  final ValueListenable<CanvasZoom> canvasZoom;
  final VoidCallback onResetZoomPressed;

  static const String resetZoomLabel = '원래 크기';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
      child: Stack(
        children: <Widget>[
          Align(
            alignment: Alignment.topCenter,
            child: EditorStatusBadge(playback: playback),
          ),
          const Align(
            alignment: Alignment.topLeft,
            child: EditorAnalysisIndicator(),
          ),
          Align(alignment: Alignment.topRight, child: _buildResetZoomButton()),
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
      ),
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
