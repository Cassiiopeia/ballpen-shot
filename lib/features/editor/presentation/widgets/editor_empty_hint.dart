import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 빈 상태 안내: 점 0개 + 정지 상태일 때만 영상 가운데 한 줄
class EditorEmptyHint extends ConsumerWidget {
  const EditorEmptyHint({super.key, required this.isPlaying});

  final ValueListenable<bool> isPlaying;

  static const String _hintMessage = '공 위치를 찍어 주세요';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool hasPoints = ref.watch(
      editorProvider.select((EditorState state) => state.points.isNotEmpty),
    );
    return IgnorePointer(
      child: Center(
        child: ValueListenableBuilder<bool>(
          valueListenable: isPlaying,
          builder: (BuildContext context, bool isPlaying, Widget? hint) {
            return AnimatedSwitcher(
              duration: BsMotion.normal,
              child: hasPoints || isPlaying ? const SizedBox.shrink() : hint,
            );
          },
          child: const BsGlassPanel(
            radius: BsRadius.pill,
            padding: EdgeInsets.symmetric(
              horizontal: BsSpacing.lg,
              vertical: BsSpacing.sm,
            ),
            child: Text(_hintMessage, style: BsTypography.body),
          ),
        ),
      ),
    );
  }
}
