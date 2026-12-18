import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 위 줄 (항상 보임): 왼쪽 닫기, 오른쪽 되돌리기·다시 실행(되돌린 뒤에만 활성)·즐겨찾기(저장된 샷)·영상 저장·완료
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
  static const String redoLabel = '다시 실행';
  static const String _doneLabel = '완료';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool canUndo = ref.watch(
      editorProvider.select((EditorState state) => state.canUndo),
    );
    final bool canRedo = ref.watch(
      editorProvider.select((EditorState state) => state.canRedo),
    );
    final String? shotId = ref.watch(
      editorSessionProvider.select((EditorSession session) => session.shotId),
    );
    return Row(
      children: <Widget>[
        BsIconButton(
          icon: Icons.close_rounded,
          semanticLabel: BsLabels.close,
          onPressed: onClosePressed,
        ),
        ?testBuildAction,
        // 버튼이 모두 나온 좁은 화면(테스트 빌드 포함)에서는 넘치지 않게 조금 줄임
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: _buildActions(ref, canUndo, canRedo, shotId),
          ),
        ),
      ],
    );
  }

  Widget _buildActions(
    WidgetRef ref,
    bool canUndo,
    bool canRedo,
    String? shotId,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        BsIconButton(
          icon: Icons.undo_rounded,
          semanticLabel: _undoLabel,
          onPressed: canUndo ? ref.read(editorProvider.notifier).undo : null,
        ),
        // 자리는 항상 확보 (되돌리기 버튼이 밀려 연속 탭이 다시 실행을 누르지 않게), 되돌린 것이 없으면 비활성
        const SizedBox(width: BsSpacing.xs),
        BsIconButton(
          icon: Icons.redo_rounded,
          semanticLabel: redoLabel,
          onPressed: canRedo ? ref.read(editorProvider.notifier).redo : null,
        ),
        // 즐겨찾기: 저장된 샷에서만
        if (onDonePressed != null && shotId != null) ...<Widget>[
          const SizedBox(width: BsSpacing.xs),
          _buildFavoriteButton(ref, shotId),
        ],
        if (onExportPressed
            case final VoidCallback onExportPressed) ...<Widget>[
          const SizedBox(width: BsSpacing.xs),
          EditorExportButton(onPressed: onExportPressed),
        ],
        if (onDonePressed != null) ...<Widget>[
          const SizedBox(width: BsSpacing.xs),
          _buildDoneButton(ref.context),
        ],
      ],
    );
  }

  Widget _buildFavoriteButton(WidgetRef ref, String shotId) {
    final bool isFavorite = ref.watch(
      shotLibraryProvider.select(
        (AsyncValue<ShotLibraryState> library) =>
            library.value?.findShot(shotId)?.isFavorite ?? false,
      ),
    );
    return BsIconButton(
      icon: isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
      semanticLabel: BsLabels.favorites,
      onPressed: () =>
          ref.read(shotLibraryProvider.notifier).toggleFavorite(shotId),
    );
  }

  /// 완료 버튼(주): 저장 중에는 같은 자리에서 진행 표시
  Widget _buildDoneButton(BuildContext context) {
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.fast),
      child: isSavingShot
          ? const SizedBox.square(
              key: ValueKey<String>('savingShot'),
              dimension: BsSizes.iconButton,
              child: Center(child: TrajectoryLoading(isCompact: true)),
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
