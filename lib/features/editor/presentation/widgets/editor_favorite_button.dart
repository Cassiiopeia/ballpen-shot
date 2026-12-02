import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 즐겨찾기 별 버튼: 저장된 샷에서만 보임, 누르면 켜고 끔
class EditorFavoriteButton extends ConsumerWidget {
  const EditorFavoriteButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? shotId = ref.watch(
      editorSessionProvider.select((EditorSession session) => session.shotId),
    );
    if (shotId == null) return const SizedBox.shrink();
    final bool isFavorite = ref.watch(
      shotLibraryProvider.select(
        (AsyncValue<ShotLibraryState> library) =>
            library.value?.findShot(shotId)?.isFavorite ?? false,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(left: BsSpacing.sm),
      child: BsIconButton(
        icon: isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
        semanticLabel: BsLabels.favorites,
        isSelected: isFavorite,
        onPressed: () =>
            ref.read(shotLibraryProvider.notifier).toggleFavorite(shotId),
      ),
    );
  }
}
