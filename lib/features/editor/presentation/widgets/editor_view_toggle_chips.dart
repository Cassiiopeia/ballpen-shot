import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 보기 켬·끔 칩 두 개: 좌우 반전, 전체 궤적 (같은 폭으로 나눔, 켜지면 흰 고리)
class EditorViewToggleChips extends ConsumerWidget {
  const EditorViewToggleChips({super.key});

  static const String mirrorLabel = '좌우 반전';
  static const String fullPathLabel = '전체 궤적';

  /// 칩 두 개가 글자를 줄이지 않고 한 줄에 들어가는 최소 폭 (같은 폭이라 넓은 칩 기준)
  static double measureMinimumWidth(TextScaler textScaler) {
    final double widestChipWidth = <double>[
      BsFilterChip.measureMinimumWidth(mirrorLabel, textScaler),
      BsFilterChip.measureMinimumWidth(fullPathLabel, textScaler),
    ].reduce((double first, double second) => first > second ? first : second);
    return widestChipWidth * 2 + BsSpacing.sm;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (bool isMirrored, bool isFullPathVisible) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.isMirrored, state.isFullPathVisible),
      ),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return Row(
      children: <Widget>[
        Expanded(
          child: BsFilterChip(
            label: mirrorLabel,
            isSelected: isMirrored,
            isExpanded: true,
            onPressed: editorNotifier.toggleMirror,
          ),
        ),
        const SizedBox(width: BsSpacing.sm),
        Expanded(
          child: BsFilterChip(
            label: fullPathLabel,
            isSelected: isFullPathVisible,
            isExpanded: true,
            onPressed: editorNotifier.toggleFullPath,
          ),
        ),
      ],
    );
  }
}
