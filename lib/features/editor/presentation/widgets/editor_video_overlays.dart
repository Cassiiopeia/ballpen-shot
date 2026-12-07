import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_chrome_visibility.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_analysis_indicator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_auto_track_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_dock.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_notice_toast.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_size_reporter.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_status_badge.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_timeline_bar.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_top_bar.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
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

/// 영상 위 가장자리 겹침 (판 없이 아이콘·글자만, 공·선이 있는 가운데는 비움)
/// 위: 위 줄(그늘 없음, 버튼마다 반투명 바탕) > 분석 표시·상태 알림 / 아래: 알림 > 유리 판(타임라인 > 옵션 시트 > 도크)
/// 영상을 가리는 위 줄만 자동 숨김(아래 타임라인·옵션 시트·도크는 항상), 몰입 보기에서는 전부 숨김
/// 유리 판 위 가장자리 y(화면 기준)를 바뀔 때마다 알림 (판 뒤에 숨는 착지 손잡이를 위로 당기는 데 씀)
class EditorVideoOverlays extends StatelessWidget {
  const EditorVideoOverlays({
    super.key,
    required this.playback,
    required this.chromeVisibility,
    required this.canvasZoom,
    required this.onResetZoomPressed,
    required this.onClosePressed,
    required this.onBottomPanelTopChanged,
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
  // 유리 판 위 가장자리 y (화면 기준)
  final ValueChanged<double> onBottomPanelTopChanged;
  final VoidCallback? onDonePressed;
  final VoidCallback? onExportPressed;
  final bool isSavingShot;
  final Widget? testBuildAction;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) =>
          _buildEdges(context, constraints.maxHeight),
    );
  }

  Widget _buildEdges(BuildContext context, double stageHeight) {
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
            child: _buildBottomEdge(context, stageHeight),
          ),
        ),
      ],
    );
  }

  /// 위 가장자리: 위 줄(자동 숨김) > 분석 표시·상태 알림(항상)
  Widget _buildTopEdge(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        buildEditorChromeFade(
          isVisible: chromeVisibility.isChromeVisible,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              BsSpacing.screenEdge,
              MediaQuery.paddingOf(context).top + BsSpacing.sm,
              BsSpacing.screenEdge,
              BsSpacing.sm,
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

  /// 아래 가장자리: 알림(항상) > 유리 판[타임라인(항상) > 옵션 시트(탭 눌렀을 때만) > 도크(항상)]
  Widget _buildBottomEdge(BuildContext context, double stageHeight) {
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
        Padding(
          padding: const EdgeInsets.only(top: BsSizes.editorBottomPanelTopGap),
          child: EditorSizeReporter(
            // 화면 높이가 바뀌면 새로 재어 알림
            key: ValueKey<double>(stageHeight),
            onSizeChanged: (Size panelSize) =>
                onBottomPanelTopChanged(stageHeight - panelSize.height),
            child: _buildBottomPanel(bottomInset),
          ),
        ),
      ],
    );
  }

  /// 유리 판: 타임라인(항상) > 옵션 시트(탭 눌렀을 때만) > 도크(항상)
  Widget _buildBottomPanel(double bottomInset) {
    return BsGlassPanel(
      canUseBlur: !_isLowMemoryDevice(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: BsSpacing.sm),
            child: EditorTimelineBar(playback: playback),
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
    );
  }

  /// 메모리 낮은 기기: 메모리 예산 등급 low (분석 시작·메모리 경고 때 바뀜, 다음 다시 그릴 때 반영) > 흐림 대신 불투명 판
  static bool _isLowMemoryDevice() =>
      MemoryBudgetController.shared.currentTier == MemoryBudgetTier.low;
}
