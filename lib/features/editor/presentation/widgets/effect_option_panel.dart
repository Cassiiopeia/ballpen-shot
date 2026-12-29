import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/editor_bounce_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';

import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_segment_picker.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_edge_fade_scroll.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_option_labels.dart';

/// 효과 묶음 5개: light 빛, motion 움직임, head 머리, landing 착지, line 선
enum EffectOptionGroup { light, motion, head, landing, line }

/// 효과 탭: 묶음 칩(빛·움직임·머리·착지·선) > 고른 묶음의 조절 한 줄 (선 묶음은 세 칸, 나머지는 두 칸)
/// 빛: 글로우·그림자, 움직임: 흐름·잔상, 머리: 머리 효과·정점, 착지: 착지 효과·페이드, 선: 선 모양·지면 페이드·전체 궤적(보기 설정)
/// 묶음마다 한 줄 (칩 줄은 넘치면 옆으로 밀기) > 패널 높이 안에 들어감, 원근은 끄는 옵션 없이 상시 (#246), 누르면 바로 궤적에 반영
class EffectOptionPanel extends StatefulWidget {
  const EffectOptionPanel({super.key});

  @override
  State<EffectOptionPanel> createState() => _EffectOptionPanelState();
}

class _EffectOptionPanelState extends State<EffectOptionPanel> {
  EffectOptionGroup _selectedGroup = EffectOptionGroup.light;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return EditorOptionPanelScroll(
      children: <Widget>[_buildGroupChips(texts), _buildGroupFields(texts)],
    );
  }

  Widget _buildGroupChips(AppLocalizations texts) {
    return BsEdgeFadeScroll(
      child: Row(
        spacing: BsSpacing.sm,
        children: <Widget>[
          for (final EffectOptionGroup group in EffectOptionGroup.values)
            BsScrollRevealTarget(
              isSelected: group == _selectedGroup,
              child: BsFilterChip(
                label: _toGroupLabel(texts, group),
                isSelected: group == _selectedGroup,
                onPressed: () => setState(() => _selectedGroup = group),
              ),
            ),
        ],
      ),
    );
  }

  static String _toGroupLabel(
    AppLocalizations texts,
    EffectOptionGroup group,
  ) => switch (group) {
    EffectOptionGroup.light => texts.editorGroupLight,
    EffectOptionGroup.motion => texts.editorGroupMotion,
    EffectOptionGroup.head => texts.editorGroupHead,
    EffectOptionGroup.landing => texts.editorGroupLanding,
    EffectOptionGroup.line => texts.editorGroupLine,
  };

  Widget _buildGroupFields(AppLocalizations texts) => switch (_selectedGroup) {
    EffectOptionGroup.light => EditorOptionPair(
      first: _buildLevelField(
        texts,
        texts.editorGlow,
        (TrajectoryStyle style) => style.glowLevel,
        (TrajectoryStyle style, TrajectoryEffectLevel level) =>
            style.copyWith(glowLevel: level),
      ),
      second: _buildLevelField(
        texts,
        texts.editorShadow,
        (TrajectoryStyle style) => style.shadowLevel,
        (TrajectoryStyle style, TrajectoryEffectLevel level) =>
            style.copyWith(shadowLevel: level),
      ),
    ),
    EffectOptionGroup.motion => EditorOptionPair(
      first: _buildToggleField(
        texts,
        texts.editorFlow,
        (TrajectoryStyle style) => style.isFlowEnabled,
        (TrajectoryStyle style, bool isEnabled) =>
            style.copyWith(isFlowEnabled: isEnabled),
      ),
      second: _buildLevelField(
        texts,
        texts.editorStreak,
        (TrajectoryStyle style) => style.streakLevel,
        (TrajectoryStyle style, TrajectoryEffectLevel level) =>
            style.copyWith(streakLevel: level),
      ),
    ),
    EffectOptionGroup.head => EditorOptionPair(
      firstChoiceLabels: <String>[
        for (final TrajectoryHeadEffect effect in TrajectoryHeadEffect.values)
          TrajectoryOptionLabels.toHeadEffectLabel(texts, effect),
      ],
      first: _buildEnumField<TrajectoryHeadEffect>(
        texts.editorHeadEffect,
        TrajectoryHeadEffect.values,
        (TrajectoryHeadEffect effect) =>
            TrajectoryOptionLabels.toHeadEffectLabel(texts, effect),
        (TrajectoryStyle style) => style.headEffect,
        (TrajectoryStyle style, TrajectoryHeadEffect effect) =>
            style.copyWith(headEffect: effect),
      ),
      second: _buildToggleField(
        texts,
        texts.editorPointApex,
        (TrajectoryStyle style) => style.hasApexMarker,
        (TrajectoryStyle style, bool isEnabled) =>
            style.copyWith(hasApexMarker: isEnabled),
      ),
      stackedSecond: _buildToggleField(
        texts,
        texts.editorPointApex,
        (TrajectoryStyle style) => style.hasApexMarker,
        (TrajectoryStyle style, bool isEnabled) =>
            style.copyWith(hasApexMarker: isEnabled),
        isLabelInline: true,
      ),
    ),
    EffectOptionGroup.landing => _LandingFields(
      effectLabels: <String>[
        for (final TrajectoryLandingEffect effect
            in TrajectoryLandingEffect.values)
          TrajectoryOptionLabels.toLandingEffectLabel(texts, effect),
      ],
      effect: _buildEnumField<TrajectoryLandingEffect>(
        texts.editorLandingEffect,
        TrajectoryLandingEffect.values,
        (TrajectoryLandingEffect effect) =>
            TrajectoryOptionLabels.toLandingEffectLabel(texts, effect),
        (TrajectoryStyle style) => style.landingEffect,
        (TrajectoryStyle style, TrajectoryLandingEffect effect) =>
            style.copyWith(landingEffect: effect),
      ),
      fade: _buildToggleField(
        texts,
        texts.editorFade,
        (TrajectoryStyle style) => style.isFadeOutEnabled,
        (TrajectoryStyle style, bool isEnabled) =>
            style.copyWith(isFadeOutEnabled: isEnabled),
        // 켬 = 착지 후 잠시 뒤 사라짐
        enabledLabel: texts.editorFadeAfterLanding,
        isFadeToggle: true,
      ),
      stackedSecond: _buildToggleField(
        texts,
        texts.editorFade,
        (TrajectoryStyle style) => style.isFadeOutEnabled,
        (TrajectoryStyle style, bool isEnabled) =>
            style.copyWith(isFadeOutEnabled: isEnabled),
        // 켬 = 착지 후 잠시 뒤 사라짐
        enabledLabel: texts.editorFadeAfterLanding,
        isFadeToggle: true,
        isLabelInline: true,
      ),
    ),
    EffectOptionGroup.line => _buildLineFields(texts),
  };

  /// 선 모양 · 지면 페이드 · 전체 궤적 (세 칸 한 줄)
  Widget _buildLineFields(AppLocalizations texts) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: <Widget>[
      Expanded(
        child: _buildEnumField<TrajectoryLinePattern>(
          texts.editorLinePattern,
          TrajectoryLinePattern.values,
          (TrajectoryLinePattern pattern) =>
              TrajectoryOptionLabels.toLinePatternLabel(texts, pattern),
          (TrajectoryStyle style) => style.linePattern,
          (TrajectoryStyle style, TrajectoryLinePattern pattern) =>
              style.copyWith(linePattern: pattern),
        ),
      ),
      const SizedBox(width: BsSpacing.md),
      Expanded(
        child: _buildToggleField(
          texts,
          texts.editorGroundFade,
          (TrajectoryStyle style) => style.isGroundFadeEnabled,
          (TrajectoryStyle style, bool isEnabled) =>
              style.copyWith(isGroundFadeEnabled: isEnabled),
        ),
      ),
      const SizedBox(width: BsSpacing.md),
      const Expanded(child: _FullPathField()),
    ],
  );

  Widget _buildEnumField<T extends Enum>(
    String label,
    List<T> choices,
    String Function(T choice) labelOf,
    T Function(TrajectoryStyle style) valueOf,
    TrajectoryStyle Function(TrajectoryStyle style, T choice) withValue,
  ) {
    return EditorStyleOptionField<T>(
      label: label,
      options: <BsSegmentOption<T>>[
        for (final T choice in choices)
          BsSegmentOption<T>(label: labelOf(choice), value: choice),
      ],
      valueOf: valueOf,
      withValue: withValue,
    );
  }

  Widget _buildLevelField(
    AppLocalizations texts,
    String label,
    TrajectoryEffectLevel Function(TrajectoryStyle style) valueOf,
    TrajectoryStyle Function(TrajectoryStyle style, TrajectoryEffectLevel level)
    withValue,
  ) {
    return EditorStyleOptionField<TrajectoryEffectLevel>(
      label: label,
      options: EditorStyleOptionField.effectLevelOptions(texts),
      valueOf: valueOf,
      withValue: withValue,
    );
  }

  Widget _buildToggleField(
    AppLocalizations texts,
    String label,
    bool Function(TrajectoryStyle style) valueOf,
    TrajectoryStyle Function(TrajectoryStyle style, bool isEnabled) withValue, {
    String? enabledLabel,
    bool isLabelInline = false,
    bool isFadeToggle = false,
  }) {
    return EditorStyleOptionField<bool>(
      label: label,
      isLabelInline: isLabelInline,
      isFadeToggle: isFadeToggle,
      options: EditorStyleOptionField.toggleOptions(
        texts,
        enabledLabel: enabledLabel,
      ),
      valueOf: valueOf,
      withValue: withValue,
    );
  }
}

/// 착지 묶음: 착지 효과 · 페이드 · 착지 뒤 튐 (튐은 끝이 착지인 타구가 정해질 때만)
class _LandingFields extends ConsumerWidget {
  const _LandingFields({
    required this.effectLabels,
    required this.effect,
    required this.fade,
    required this.stackedSecond,
  });

  // 착지 효과 선택지: 칸 폭에서 글자가 작아지면 한 줄 전체 폭
  final List<String> effectLabels;
  final Widget effect;
  final Widget fade;
  // 두 칸을 위아래로 놓을 때의 페이드 칸
  final Widget stackedSecond;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final BallFlight? flight = ref.watch(
      editorProvider.select(EditorBounceActions.findBounceTarget),
    );
    if (flight == null) {
      return EditorOptionPair(
        firstChoiceLabels: effectLabels,
        first: effect,
        second: fade,
        stackedSecond: stackedSecond,
      );
    }
    final AppLocalizations texts = AppLocalizations.of(context);
    final bool isPro = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.hasAllLineStyles,
      ),
    );
    final bool isEnabled = flight.bounceRestOffset != null;
    void apply(bool isNextEnabled) => ref
        .read(editorProvider.notifier)
        .setBounceEnabled(isEnabled: isNextEnabled);
    final Widget bounce = EditorOptionField(
      label: texts.editorBounce,
      freeName: isPro ? null : texts.commonOff,
      child: TrajectorySegmentPicker<bool>(
        options: EditorStyleOptionField.toggleOptions(texts),
        selectedValue: isEnabled,
        // 켜는 것만 잠금: 지우기는 누구나
        isLocked: !isPro && !isEnabled,
        onPicked: apply,
        onLockedPicked: (_) => unawaited(_offerPro(context, ref, apply)),
      ),
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double columnWidth =
            (constraints.maxWidth - BsSpacing.md * 2) / 3;
        if (BsSegmentedControl.isCramped(context, effectLabels, columnWidth)) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              effect,
              const SizedBox(height: BsSpacing.sm),
              EditorOptionPair(first: fade, second: bounce),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(child: effect),
            const SizedBox(width: BsSpacing.md),
            Expanded(child: fade),
            const SizedBox(width: BsSpacing.md),
            Expanded(child: bounce),
          ],
        );
      },
    );
  }
}

/// PRO 안내 > 샀으면 튐 켜기
Future<void> _offerPro(
  BuildContext context,
  WidgetRef ref,
  ValueChanged<bool> apply,
) async {
  await showProOfferSheet(context, ref);
  if (context.mounted && ref.read(featureAccessProvider).hasAllLineStyles) {
    apply(true);
  }
}

/// 전체 궤적 켬·끔: 스타일이 아닌 편집 화면 보기 설정
class _FullPathField extends ConsumerWidget {
  const _FullPathField();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isFullPathVisible = ref.watch(
      editorProvider.select((EditorState state) => state.isFullPathVisible),
    );
    final AppLocalizations texts = AppLocalizations.of(context);
    return EditorOptionField(
      label: texts.editorFullPath,
      child: BsSegmentedControl<bool>(
        options: EditorStyleOptionField.toggleOptions(texts),
        selectedValue: isFullPathVisible,
        onChanged: (_) => ref.read(editorProvider.notifier).toggleFullPath(),
      ),
    );
  }
}
