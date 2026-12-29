import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_video_info_sheet.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_button.dart';
import 'package:ballpen_shot/features/editor/application/landing_guide_notifier.dart';
import 'package:ballpen_shot/features/editor/application/landing_knob.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 위 줄 (항상 보임): 왼쪽 닫기, 오른쪽 되돌리기·다시 실행(되돌린 뒤에만 활성)·즐겨찾기·정보(저장된 샷)·영상 저장(주)
/// 보관함 저장은 닫기에서 처리, 즐겨찾기는 샷 저장 가능할 때만, 영상 저장은 영상 합성 가능할 때만, testBuildAction 은 테스트 빌드 전용 버튼 자리(왼쪽 끝)
class EditorTopBar extends ConsumerWidget {
  const EditorTopBar({
    super.key,
    required this.onClosePressed,
    this.isShotSaveSupported = false,
    this.onExportPressed,
    this.isSavingShot = false,
    this.testBuildAction,
  });

  // 줄여도 누름 영역이 44 는 남는 배율 (이보다 더 줄여야 하면 영상 저장의 글자를 뺌)
  static const double _minimumScale = 44 / BsSizes.touchTarget;

  final VoidCallback onClosePressed;
  // false: 보관함 저장 불가 (웹)
  final bool isShotSaveSupported;
  // null: 영상 저장 불가 (웹, 영상 파일 경로 없음)
  final VoidCallback? onExportPressed;
  final bool isSavingShot;
  // 테스트 빌드 전용 버튼 (정식 빌드는 null)
  final Widget? testBuildAction;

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
    // 착지 안내가 보이는 동안: 건너뛰기를 조작부 줄에, 즐겨찾기·정보는 잠시 내림 (자리 확보, 한 번에 하나)
    final bool isLandingGuideShown =
        ref.watch(landingGuideProvider) &&
        ref.watch(landingKnobFlightIndexProvider) != null;
    return Row(
      children: <Widget>[
        BsIconButton(
          icon: Icons.close_rounded,
          semanticLabel: AppLocalizations.of(context).commonClose,
          onPressed: onClosePressed,
        ),
        ?testBuildAction,
        if (isLandingGuideShown) ...<Widget>[
          const SizedBox(width: BsSpacing.xs),
          BsPillButton(
            label: AppLocalizations.of(context).introSkip,
            onPressed: ref.read(landingGuideProvider.notifier).finish,
          ),
        ],
        // 조금 넘치면 줄이고, 많이 좁으면 영상 저장의 글자를 뺌
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) =>
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: _buildActions(
                    ref,
                    canUndo,
                    canRedo,
                    isLandingGuideShown ? null : shotId,
                    isExportIconOnly:
                        _measureActionsWidth(
                              context,
                              isLandingGuideShown ? null : shotId,
                            ) *
                            _minimumScale >
                        constraints.maxWidth,
                  ),
                ),
          ),
        ),
      ],
    );
  }

  /// 영상 저장에 글자를 둔 버튼 줄의 폭 (아이콘 버튼은 누름 폭 기준)
  double _measureActionsWidth(BuildContext context, String? shotId) {
    final int iconButtonCount = isShotSaveSupported && shotId != null ? 4 : 2;
    final double iconButtonsWidth =
        iconButtonCount * BsSizes.touchTarget +
        (iconButtonCount - 1) * BsSpacing.xs;
    if (onExportPressed == null) return iconButtonsWidth;
    return iconButtonsWidth +
        BsSpacing.xs +
        EditorExportButton.measureLabeledWidth(context);
  }

  Widget _buildActions(
    WidgetRef ref,
    bool canUndo,
    bool canRedo,
    String? shotId, {
    required bool isExportIconOnly,
  }) {
    final AppLocalizations texts = AppLocalizations.of(ref.context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        BsIconButton(
          icon: Icons.undo_rounded,
          semanticLabel: texts.commonUndo,
          onPressed: canUndo ? ref.read(editorProvider.notifier).undo : null,
        ),
        // 자리는 항상 확보 (되돌리기 버튼이 밀려 연속 탭이 다시 실행을 누르지 않게), 되돌린 것이 없으면 비활성
        const SizedBox(width: BsSpacing.xs),
        BsIconButton(
          icon: Icons.redo_rounded,
          semanticLabel: texts.editorRedo,
          onPressed: canRedo ? ref.read(editorProvider.notifier).redo : null,
        ),
        // 즐겨찾기·정보: 저장된 샷에서만
        if (isShotSaveSupported && shotId != null) ...<Widget>[
          const SizedBox(width: BsSpacing.xs),
          _buildFavoriteButton(ref, shotId),
          const SizedBox(width: BsSpacing.xs),
          BsIconButton(
            icon: Icons.info_outline_rounded,
            semanticLabel: texts.libraryBarInfo,
            onPressed: () => ShotVideoInfoSheet.show(ref.context, shotId),
          ),
        ],
        if (onExportPressed
            case final VoidCallback onExportPressed) ...<Widget>[
          const SizedBox(width: BsSpacing.xs),
          _buildExportButton(
            ref.context,
            onExportPressed,
            isIconOnly: isExportIconOnly,
          ),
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
      semanticLabel: AppLocalizations.of(ref.context).commonFavorites,
      onPressed: () =>
          ref.read(shotLibraryProvider.notifier).toggleFavorite(shotId),
    );
  }

  /// 영상 저장(주 버튼): 샷 저장 중에는 같은 자리에서 진행 표시
  Widget _buildExportButton(
    BuildContext context,
    VoidCallback onExportPressed, {
    required bool isIconOnly,
  }) {
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.fast),
      child: isSavingShot
          ? const SizedBox.square(
              key: ValueKey<String>('savingShot'),
              dimension: BsSizes.iconButton,
              child: Center(child: TrajectoryLoading(isCompact: true)),
            )
          : EditorExportButton(
              onPressed: onExportPressed,
              isIconOnly: isIconOnly,
            ),
    );
  }
}
