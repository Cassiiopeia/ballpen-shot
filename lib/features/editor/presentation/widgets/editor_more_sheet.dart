import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 더보기 시트: 자주 쓰지 않는 편집 동작 (즐겨찾기, 다시 실행)
/// 즐겨찾기는 저장된 샷에서만, 켜짐을 시트에서 바로 확인 / 다시 실행은 닫으며 적용
class EditorMoreSheet extends ConsumerWidget {
  const EditorMoreSheet({super.key, required this.canFavorite});

  // false: 샷 저장 불가 (웹)
  final bool canFavorite;

  static const String redoLabel = '다시 실행';

  static Future<void> show(BuildContext context, {required bool canFavorite}) {
    return showBsBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) =>
          EditorMoreSheet(canFavorite: canFavorite),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? shotId = ref.watch(
      editorSessionProvider.select((EditorSession session) => session.shotId),
    );
    final bool canRedo = ref.watch(
      editorProvider.select((EditorState state) => state.canRedo),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (canFavorite && shotId != null) ...<Widget>[
          _buildFavoriteButton(ref, shotId),
          const SizedBox(height: BsSpacing.sm),
        ],
        BsPillButton(
          label: redoLabel,
          icon: Icons.redo_rounded,
          isExpanded: true,
          onPressed: canRedo
              ? () {
                  ref.read(editorProvider.notifier).redo();
                  Navigator.of(context).pop();
                }
              : null,
        ),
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
    return BsPillButton(
      label: BsLabels.favorites,
      icon: isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
      isPrimary: isFavorite,
      isExpanded: true,
      onPressed: () =>
          ref.read(shotLibraryProvider.notifier).toggleFavorite(shotId),
    );
  }
}
