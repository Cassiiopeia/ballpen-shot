import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_more_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/components/bs_progress_spinner.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 위 줄 (항상 보임): 왼쪽 닫기, 오른쪽 되돌리기·더보기(즐겨찾기·다시 실행)·영상 저장·완료
/// 즐겨찾기와 완료는 샷 저장 가능할 때만, 영상 저장은 영상 합성 가능할 때만, testBuildAction 은 테스트 빌드 전용 버튼 자리(왼쪽 끝)
class EditorTopBar extends ConsumerWidget {
  const EditorTopBar({
    super.key,
    required this.onClosePressed,
    this.onDonePressed,
    this.onExportPressed,
    this.isSavingShot = false,
    this.testBuildAction,
  });

  final VoidCallback onClosePressed;
  // null: 저장 불가 (웹)
  final VoidCallback? onDonePressed;
  // null: 영상 저장 불가 (웹, 영상 파일 경로 없음)
  final VoidCallback? onExportPressed;
  final bool isSavingShot;
  // 테스트 빌드 전용 버튼 (정식 빌드는 null)
  final Widget? testBuildAction;

  static const String _undoLabel = BsLabels.undo;
  static const String moreLabel = '더보기';
  static const String _doneLabel = '완료';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool canUndo = ref.watch(
      editorProvider.select((EditorState state) => state.canUndo),
    );
    return Row(
      children: <Widget>[
        BsIconButton(
          icon: Icons.close_rounded,
          semanticLabel: BsLabels.close,
          onPressed: onClosePressed,
        ),
        ?testBuildAction,
        const Spacer(),
        BsIconButton(
          icon: Icons.undo_rounded,
          semanticLabel: _undoLabel,
          onPressed: canUndo ? ref.read(editorProvider.notifier).undo : null,
        ),
        const SizedBox(width: BsSpacing.xs),
        BsIconButton(
          icon: Icons.more_horiz_rounded,
          semanticLabel: moreLabel,
          onPressed: () =>
              EditorMoreSheet.show(context, canFavorite: onDonePressed != null),
        ),
        if (onExportPressed
            case final VoidCallback onExportPressed) ...<Widget>[
          const SizedBox(width: BsSpacing.xs),
          EditorExportButton(onPressed: onExportPressed),
        ],
        if (onDonePressed != null) ...<Widget>[
          const SizedBox(width: BsSpacing.xs),
          _buildDoneButton(),
        ],
      ],
    );
  }

  /// 완료 버튼(주): 저장 중에는 같은 자리에서 진행 표시
  Widget _buildDoneButton() {
    return AnimatedSwitcher(
      duration: BsMotion.fast,
      child: isSavingShot
          ? const SizedBox.square(
              key: ValueKey<String>('savingShot'),
              dimension: BsSizes.iconButton,
              child: Center(child: BsProgressSpinner()),
            )
          : BsPillButton(
              label: _doneLabel,
              isCompact: true,
              isPrimary: true,
              onPressed: onDonePressed,
            ),
    );
  }
}
