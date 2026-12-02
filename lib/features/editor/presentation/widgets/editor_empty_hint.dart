import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 빈 상태 안내: 점 0개 + 정지 + 자동 감지가 분석 중이거나 결과를 쥐고 있지 않을 때만 영상 가운데 한 줄
/// (분석이 끝나 못 찾았거나 분석 불가 환경이면 보임)
class EditorEmptyHint extends ConsumerWidget {
  const EditorEmptyHint({super.key, required this.isPlaying});

  final ValueListenable<bool> isPlaying;

  static const String _hintMessage = '공 위치를 찍어 주세요';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool hasPoints = ref.watch(
      editorProvider.select((EditorState state) => state.points.isNotEmpty),
    );
    final bool hasAutomaticGuidance = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) => state.hasAutomaticGuidance,
      ),
    );
    return IgnorePointer(
      child: Center(
        child: ValueListenableBuilder<bool>(
          valueListenable: isPlaying,
          builder: (BuildContext context, bool isPlaying, Widget? hint) {
            return AnimatedSwitcher(
              duration: BsMotion.normal,
              child: hasPoints || isPlaying || hasAutomaticGuidance
                  ? const SizedBox.shrink()
                  : hint,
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
