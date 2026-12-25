import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 기본 스타일 알약: 지금 스타일을 새 영상의 시작 스타일로 지정, 이미 기본값이면 체크 표시
class EditorDefaultStyleButton extends ConsumerWidget {
  const EditorDefaultStyleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrajectoryStyle style = ref.watch(
      editorProvider.select((EditorState state) => state.style),
    );
    final TrajectoryStyle? defaultStyle = ref.watch(
      shotLibraryProvider.select(
        (AsyncValue<ShotLibraryState> library) => library.value?.defaultStyle,
      ),
    );
    final bool isDefaultStyle = style == defaultStyle;
    final AppLocalizations texts = AppLocalizations.of(context);
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.fast),
      child: BsPillButton(
        key: ValueKey<bool>(isDefaultStyle),
        label: isDefaultStyle
            ? texts.editorIsDefault
            : texts.editorUseAsDefault,
        icon: isDefaultStyle ? Icons.check_rounded : null,
        isCompact: true,
        onPressed: () =>
            ref.read(shotLibraryProvider.notifier).saveDefaultStyle(style),
      ),
    );
  }
}
