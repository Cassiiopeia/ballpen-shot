import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 효과 탭: 세기 4개(글로우·그림자·원근·잔상: 끔·약하게·강하게), 켬·끔 3개(지면 페이드·페이드·공 표식)
/// 두 칸씩 한 줄, 값 전체가 보이고 누르면 바로 궤적에 반영
class EffectOptionPanel extends StatelessWidget {
  const EffectOptionPanel({super.key});

  static const String _glowLabel = '글로우';
  static const String _shadowLabel = '그림자';
  static const String _depthLabel = '원근';
  static const String _streakLabel = '잔상';
  static const String _groundFadeLabel = '지면 페이드';
  static const String _fadeOutLabel = '페이드';
  static const String _ballMarkerLabel = '공 표식';

  @override
  Widget build(BuildContext context) {
    return EditorOptionPanelScroll(
      children: <Widget>[
        EditorOptionPair(
          first: _buildLevelField(
            _glowLabel,
            (TrajectoryStyle style) => style.glowLevel,
            (TrajectoryStyle style, TrajectoryEffectLevel level) =>
                style.copyWith(glowLevel: level),
          ),
          second: _buildLevelField(
            _shadowLabel,
            (TrajectoryStyle style) => style.shadowLevel,
            (TrajectoryStyle style, TrajectoryEffectLevel level) =>
                style.copyWith(shadowLevel: level),
          ),
        ),
        EditorOptionPair(
          first: _buildLevelField(
            _depthLabel,
            (TrajectoryStyle style) => style.depthLevel,
            (TrajectoryStyle style, TrajectoryEffectLevel level) =>
                style.copyWith(depthLevel: level),
          ),
          second: _buildLevelField(
            _streakLabel,
            (TrajectoryStyle style) => style.streakLevel,
            (TrajectoryStyle style, TrajectoryEffectLevel level) =>
                style.copyWith(streakLevel: level),
          ),
        ),
        EditorOptionPair(
          first: _buildToggleField(
            _groundFadeLabel,
            (TrajectoryStyle style) => style.isGroundFadeEnabled,
            (TrajectoryStyle style, bool isEnabled) =>
                style.copyWith(isGroundFadeEnabled: isEnabled),
          ),
          second: _buildToggleField(
            _fadeOutLabel,
            (TrajectoryStyle style) => style.isFadeOutEnabled,
            (TrajectoryStyle style, bool isEnabled) =>
                style.copyWith(isFadeOutEnabled: isEnabled),
            // 켬 = 착지 후 잠시 뒤 사라짐
            enabledLabel: TrajectoryStyleOptions.fadeOutEnabledLabel,
          ),
        ),
        EditorOptionPair(
          first: _buildToggleField(
            _ballMarkerLabel,
            (TrajectoryStyle style) => style.hasBallMarker,
            (TrajectoryStyle style, bool isEnabled) =>
                style.copyWith(hasBallMarker: isEnabled),
          ),
        ),
      ],
    );
  }

  Widget _buildLevelField(
    String label,
    TrajectoryEffectLevel Function(TrajectoryStyle style) valueOf,
    TrajectoryStyle Function(TrajectoryStyle style, TrajectoryEffectLevel level)
    withValue,
  ) {
    return EditorStyleOptionField<TrajectoryEffectLevel>(
      label: label,
      options: EditorStyleOptionField.effectLevelOptions(),
      valueOf: valueOf,
      withValue: withValue,
    );
  }

  Widget _buildToggleField(
    String label,
    bool Function(TrajectoryStyle style) valueOf,
    TrajectoryStyle Function(TrajectoryStyle style, bool isEnabled) withValue, {
    String enabledLabel = TrajectoryStyleOptions.onLabel,
  }) {
    return EditorStyleOptionField<bool>(
      label: label,
      options: EditorStyleOptionField.toggleOptions(enabledLabel: enabledLabel),
      valueOf: valueOf,
      withValue: withValue,
    );
  }
}
