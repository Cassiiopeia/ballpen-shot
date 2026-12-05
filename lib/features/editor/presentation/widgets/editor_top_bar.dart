import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_favorite_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/components/bs_progress_spinner.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 위 줄: 왼쪽 닫기·즐겨찾기, 오른쪽 (확대 상태에서만) 원래 크기·되돌리기·다시 실행·완료
/// 즐겨찾기와 완료는 저장할 수 있을 때만 (onDonePressed가 있을 때), testBuildAction 은 테스트 빌드 전용 버튼 자리(왼쪽 끝)
class EditorTopBar extends ConsumerWidget {
  const EditorTopBar({
    super.key,
    required this.onClosePressed,
    required this.canvasZoom,
    required this.onResetZoomPressed,
    this.onDonePressed,
    this.isSavingShot = false,
    this.testBuildAction,
  });

  final VoidCallback onClosePressed;
  final ValueListenable<CanvasZoom> canvasZoom;
  final VoidCallback onResetZoomPressed;
  // null: 저장 불가 (웹)
  final VoidCallback? onDonePressed;
  final bool isSavingShot;
  // 테스트 빌드 전용 버튼 (정식 빌드는 null)
  final Widget? testBuildAction;

  static const String _undoLabel = BsLabels.undo;
  static const String _redoLabel = '다시 실행';
  static const String _resetZoomLabel = '원래 크기';
  static const String _doneLabel = '완료';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (bool canUndo, bool canRedo) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.canUndo, state.canRedo),
      ),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return Row(
      children: <Widget>[
        BsIconButton(
          icon: Icons.close_rounded,
          semanticLabel: BsLabels.close,
          onPressed: onClosePressed,
        ),
        if (onDonePressed != null) const EditorFavoriteButton(),
        ?testBuildAction,
        const Spacer(),
        _buildResetZoomButton(),
        BsIconButton(
          icon: Icons.undo_rounded,
          semanticLabel: _undoLabel,
          onPressed: canUndo ? editorNotifier.undo : null,
        ),
        const SizedBox(width: BsSpacing.sm),
        BsIconButton(
          icon: Icons.redo_rounded,
          semanticLabel: _redoLabel,
          onPressed: canRedo ? editorNotifier.redo : null,
        ),
        if (onDonePressed != null) ...<Widget>[
          const SizedBox(width: BsSpacing.sm),
          _buildDoneButton(),
        ],
      ],
    );
  }

  /// 완료 버튼: 저장 중에는 같은 자리에서 진행 표시
  Widget _buildDoneButton() {
    return AnimatedSwitcher(
      duration: BsMotion.fast,
      child: isSavingShot
          ? const SizedBox.square(
              dimension: BsSizes.iconButton,
              child: Center(child: BsProgressSpinner()),
            )
          : BsPillButton(
              label: _doneLabel,
              isPrimary: true,
              isCompact: true,
              onPressed: onDonePressed,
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
      child: Padding(
        padding: const EdgeInsets.only(right: BsSpacing.sm),
        child: BsIconButton(
          icon: Icons.zoom_in_map_rounded,
          semanticLabel: _resetZoomLabel,
          onPressed: onResetZoomPressed,
        ),
      ),
    );
  }
}
