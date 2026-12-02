import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_row.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';

/// 효과 패널: 글로우·그림자·원근·잔상(끔 > 약하게 > 강하게 순환), 페이드·공 표식(켬·끔)
/// 타일 6개는 가로 스크롤, 다음 타일이 걸쳐 보이게 배치
class EffectOptionPanel extends ConsumerWidget {
  const EffectOptionPanel({super.key});

  static const String _glowLabel = '글로우';
  static const String _shadowLabel = '그림자';
  static const String _depthLabel = '원근';
  static const String _streakLabel = '잔상';
  static const String _fadeOutLabel = '페이드';
  static const String _ballMarkerLabel = '공 표식';

  // 한 화면에 보이는 타일 수 (다섯째 타일이 반쯤 걸쳐 보임)
  static const double _peekingTileCount = 4.5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (
      TrajectoryEffectLevel glowLevel,
      TrajectoryEffectLevel shadowLevel,
      TrajectoryEffectLevel depthLevel,
      TrajectoryEffectLevel streakLevel,
      bool isFadeOutEnabled,
      bool hasBallMarker,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) => (
          state.style.glowLevel,
          state.style.shadowLevel,
          state.style.depthLevel,
          state.style.streakLevel,
          state.style.isFadeOutEnabled,
          state.style.hasBallMarker,
        ),
      ),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return EditorOptionRow(
      isScrollable: true,
      peekingChildCount: _peekingTileCount,
      children: <Widget>[
        BsOptionTile(
          label: _glowLabel,
          valueLabel: TrajectoryStyleOptions.toEffectLevelLabel(glowLevel),
          icon: Icons.flare_rounded,
          isSelected: glowLevel != TrajectoryEffectLevel.off,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) => style.copyWith(
              glowLevel: TrajectoryStyleOptions.nextEffectLevel(
                style.glowLevel,
              ),
            ),
          ),
        ),
        BsOptionTile(
          label: _shadowLabel,
          valueLabel: TrajectoryStyleOptions.toEffectLevelLabel(shadowLevel),
          icon: Icons.tonality_rounded,
          isSelected: shadowLevel != TrajectoryEffectLevel.off,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) => style.copyWith(
              shadowLevel: TrajectoryStyleOptions.nextEffectLevel(
                style.shadowLevel,
              ),
            ),
          ),
        ),
        BsOptionTile(
          label: _depthLabel,
          valueLabel: TrajectoryStyleOptions.toEffectLevelLabel(depthLevel),
          icon: Icons.filter_tilt_shift_rounded,
          isSelected: depthLevel != TrajectoryEffectLevel.off,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) => style.copyWith(
              depthLevel: TrajectoryStyleOptions.nextEffectLevel(
                style.depthLevel,
              ),
            ),
          ),
        ),
        BsOptionTile(
          label: _streakLabel,
          valueLabel: TrajectoryStyleOptions.toEffectLevelLabel(streakLevel),
          icon: Icons.bolt_rounded,
          isSelected: streakLevel != TrajectoryEffectLevel.off,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) => style.copyWith(
              streakLevel: TrajectoryStyleOptions.nextEffectLevel(
                style.streakLevel,
              ),
            ),
          ),
        ),
        BsOptionTile(
          label: _fadeOutLabel,
          valueLabel: TrajectoryStyleOptions.toToggleLabel(isFadeOutEnabled),
          icon: Icons.blur_linear_rounded,
          isSelected: isFadeOutEnabled,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) =>
                style.copyWith(isFadeOutEnabled: !style.isFadeOutEnabled),
          ),
        ),
        BsOptionTile(
          label: _ballMarkerLabel,
          valueLabel: TrajectoryStyleOptions.toToggleLabel(hasBallMarker),
          icon: Icons.sports_golf_rounded,
          isSelected: hasBallMarker,
          onPressed: () => editorNotifier.updateStyle(
            (TrajectoryStyle style) =>
                style.copyWith(hasBallMarker: !style.hasBallMarker),
          ),
        ),
      ],
    );
  }
}
