import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_chrome_visibility.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_analysis_indicator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_auto_track_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_dock.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_notice_toast.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_status_badge.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_timeline_bar.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_top_bar.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_gradients.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 겹침 페이드: 보일 때만 누를 수 있음 (0.25초)
Widget buildEditorChromeFade({required bool isVisible, required Widget child}) {
  return IgnorePointer(
    ignoring: !isVisible,
    child: AnimatedOpacity(
      opacity: isVisible ? 1 : 0,
      duration: BsMotion.chromeFade,
      child: child,
    ),
  );
}

/// 영상 위 가장자리 겹침 (판 없이 그늘 위에 아이콘·글자만, 공·선이 있는 가운데는 비움)
/// 위: 그늘 > 위 줄 > 분석 표시·상태 알림 / 아래: 알림 > 그늘 + 타임라인 > 옵션 시트 > 도크
/// 위 줄·타임라인은 자동 숨김(도크는 남음), 몰입 보기에서는 전부 숨김
class EditorVideoOverlays extends StatelessWidget {
  const EditorVideoOverlays({
    super.key,
    required this.playback,
    required this.chromeVisibility,
    required this.canvasZoom,
    required this.onResetZoomPressed,
    required this.onClosePressed,
    this.onDonePressed,
    this.onExportPressed,
    this.isSavingShot = false,
    this.testBuildAction,
  });

  final EditorPlayback playback;
  final EditorChromeVisibility chromeVisibility;
  final ValueNotifier<CanvasZoom> canvasZoom;
  final VoidCallback onResetZoomPressed;
  final VoidCallback onClosePressed;
  final VoidCallback? onDonePressed;
  final VoidCallback? onExportPressed;
  final bool isSavingShot;
  final Widget? testBuildAction;

  @override
  Widget build(BuildContext context) {
    final bool isImmersive = chromeVisibility.isImmersive;
    return Stack(
      children: <Widget>[
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: buildEditorChromeFade(
            isVisible: !isImmersive,
            child: _buildTopEdge(context),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: buildEditorChromeFade(
            isVisible: !isImmersive,
            child: _buildBottomEdge(context),
          ),
        ),
      ],
    );
  }

  /// 위 가장자리: 그늘(누르기 통과) 위 위 줄(자동 숨김) > 분석 표시·상태 알림(항상)
  Widget _buildTopEdge(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        buildEditorChromeFade(
          isVisible: chromeVisibility.isChromeVisible,
          child: Stack(
            children: <Widget>[
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: BsGradients.videoTopEdge,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  BsSpacing.screenEdge,
                  MediaQuery.paddingOf(context).top + BsSpacing.sm,
                  BsSpacing.screenEdge,
                  BsSizes.videoEdgeShadeFadeHeight,
                ),
                child: EditorTopBar(
                  onClosePressed: onClosePressed,
                  canvasZoom: canvasZoom,
                  onResetZoomPressed: onResetZoomPressed,
                  onDonePressed: onDonePressed,
                  onExportPressed: onExportPressed,
                  isSavingShot: isSavingShot,
                  testBuildAction: testBuildAction,
                ),
              ),
            ],
          ),
        ),
        Padding(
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
            ],
          ),
        ),
      ],
    );
  }

  /// 아래 가장자리: 알림(항상) > 타임라인(자동 숨김) > 옵션 시트(탭 눌렀을 때만) > 도크(항상)
  /// 그늘 2겹: 타임라인부터 바닥까지(자동 숨김과 함께 사라짐), 도크 뒤(항상, 글자 읽힘)
  Widget _buildBottomEdge(BuildContext context) {
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const EditorNoticeToast(),
              EditorAutoTrackLayer(playback: playback),
            ],
          ),
        ),
        Stack(
          children: <Widget>[
            Positioned.fill(
              child: buildEditorChromeFade(
                isVisible: chromeVisibility.isChromeVisible,
                child: _buildBottomShade(),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height:
                  BsSizes.tabBarHeight +
                  bottomInset +
                  BsSizes.videoEdgeShadeFadeHeight,
              child: _buildBottomShade(),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                buildEditorChromeFade(
                  isVisible: chromeVisibility.isChromeVisible,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: BsSizes.videoEdgeShadeFadeHeight,
                    ),
                    child: EditorTimelineBar(playback: playback),
                  ),
                ),
                EditorOptionSheet(
                  playback: playback,
                  canSaveDefaultStyle: onDonePressed != null,
                ),
                Padding(
                  padding: EdgeInsets.only(bottom: bottomInset),
                  child: const EditorDock(),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// 아래 가장자리 그늘 (누르기 통과)
  Widget _buildBottomShade() {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: BsGradients.videoBottomEdge),
      ),
    );
  }
}
