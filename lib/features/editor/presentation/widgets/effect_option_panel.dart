import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_toggle_option_tile.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';

/// 효과 패널: 글로우·그림자·원근·잔상(끔 > 약하게 > 강하게 순환), 가장자리·지면 페이드·페이드·공 표식(켬·끔)
/// 타일 8개는 가로 스크롤, 다음 타일이 걸쳐 보이게 배치
class EffectOptionPanel extends StatelessWidget {
  const EffectOptionPanel({super.key});

  static const String _glowLabel = '글로우';
  static const String _shadowLabel = '그림자';
  static const String _depthLabel = '원근';
  static const String _streakLabel = '잔상';
  static const String _edgeLabel = '가장자리';
  static const String _groundFadeLabel = '지면 페이드';
  static const String _fadeOutLabel = '페이드';
  static const String _ballMarkerLabel = '공 표식';

  @override
  Widget build(BuildContext context) {
    return EditorOptionRow(
      isScrollable: true,
      peekingChildCount: EditorOptionRow.scrollablePeekingChildCount,
      children: <Widget>[
        _EffectLevelTile(
          label: _glowLabel,
          icon: Icons.flare_rounded,
          levelOf: (TrajectoryStyle style) => style.glowLevel,
          withLevel: (TrajectoryStyle style, TrajectoryEffectLevel level) =>
              style.copyWith(glowLevel: level),
        ),
        _EffectLevelTile(
          label: _shadowLabel,
          icon: Icons.tonality_rounded,
          levelOf: (TrajectoryStyle style) => style.shadowLevel,
          withLevel: (TrajectoryStyle style, TrajectoryEffectLevel level) =>
              style.copyWith(shadowLevel: level),
        ),
        _EffectLevelTile(
          label: _depthLabel,
          icon: Icons.filter_tilt_shift_rounded,
          levelOf: (TrajectoryStyle style) => style.depthLevel,
          withLevel: (TrajectoryStyle style, TrajectoryEffectLevel level) =>
              style.copyWith(depthLevel: level),
        ),
        _EffectLevelTile(
          label: _streakLabel,
          icon: Icons.bolt_rounded,
          levelOf: (TrajectoryStyle style) => style.streakLevel,
          withLevel: (TrajectoryStyle style, TrajectoryEffectLevel level) =>
              style.copyWith(streakLevel: level),
        ),
        _EffectToggleTile(
          label: _edgeLabel,
          icon: Icons.border_style_rounded,
          isEnabledOf: (TrajectoryStyle style) => style.hasEdge,
          withEnabled: (TrajectoryStyle style, bool isEnabled) =>
              style.copyWith(hasEdge: isEnabled),
        ),
        _EffectToggleTile(
          label: _groundFadeLabel,
          icon: Icons.gradient_rounded,
          isEnabledOf: (TrajectoryStyle style) => style.isGroundFadeEnabled,
          withEnabled: (TrajectoryStyle style, bool isEnabled) =>
              style.copyWith(isGroundFadeEnabled: isEnabled),
        ),
        _EffectToggleTile(
          label: _fadeOutLabel,
          icon: Icons.blur_linear_rounded,
          enabledValueLabel: TrajectoryStyleOptions.fadeOutEnabledLabel,
          isEnabledOf: (TrajectoryStyle style) => style.isFadeOutEnabled,
          withEnabled: (TrajectoryStyle style, bool isEnabled) =>
              style.copyWith(isFadeOutEnabled: isEnabled),
        ),
        _EffectToggleTile(
          label: _ballMarkerLabel,
          icon: Icons.sports_golf_rounded,
          isEnabledOf: (TrajectoryStyle style) => style.hasBallMarker,
          withEnabled: (TrajectoryStyle style, bool isEnabled) =>
              style.copyWith(hasBallMarker: isEnabled),
        ),
      ],
    );
  }
}

/// 세기(끔·약·강) 효과 타일: 스타일의 해당 세기를 값 문구로, 켜져 있으면 선택 표시, 누르면 다음 세기
class _EffectLevelTile extends ConsumerWidget {
  const _EffectLevelTile({
    required this.label,
    required this.icon,
    required this.levelOf,
    required this.withLevel,
  });

  final String label;
  final IconData icon;
  // 스타일 > 이 타일의 세기
  final TrajectoryEffectLevel Function(TrajectoryStyle style) levelOf;
  // (스타일, 새 세기) > 세기를 바꾼 스타일
  final TrajectoryStyle Function(
    TrajectoryStyle style,
    TrajectoryEffectLevel level,
  )
  withLevel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrajectoryEffectLevel level = ref.watch(
      editorProvider.select((EditorState state) => levelOf(state.style)),
    );
    return BsOptionTile(
      label: label,
      valueLabel: TrajectoryStyleOptions.toEffectLevelLabel(level),
      icon: icon,
      isSelected: level != TrajectoryEffectLevel.off,
      onPressed: () => ref
          .read(editorProvider.notifier)
          .updateStyle(
            (TrajectoryStyle style) => withLevel(
              style,
              TrajectoryStyleOptions.nextEffectLevel(levelOf(style)),
            ),
          ),
    );
  }
}

/// 켬·끔 효과 타일: 스타일의 해당 켬·끔을 보여 주고 누르면 반대로
class _EffectToggleTile extends ConsumerWidget {
  const _EffectToggleTile({
    required this.label,
    required this.icon,
    required this.isEnabledOf,
    required this.withEnabled,
    this.enabledValueLabel = TrajectoryStyleOptions.onLabel,
  });

  final String label;
  final IconData icon;
  final String enabledValueLabel;
  // 스타일 > 이 타일의 켬·끔
  final bool Function(TrajectoryStyle style) isEnabledOf;
  // (스타일, 새 켬·끔) > 켬·끔을 바꾼 스타일
  final TrajectoryStyle Function(TrajectoryStyle style, bool isEnabled)
  withEnabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isEnabled = ref.watch(
      editorProvider.select((EditorState state) => isEnabledOf(state.style)),
    );
    return EditorToggleOptionTile(
      label: label,
      icon: icon,
      isEnabled: isEnabled,
      enabledValueLabel: enabledValueLabel,
      onPressed: () => ref
          .read(editorProvider.notifier)
          .updateStyle(
            (TrajectoryStyle style) => withEnabled(style, !isEnabledOf(style)),
          ),
    );
  }
}
