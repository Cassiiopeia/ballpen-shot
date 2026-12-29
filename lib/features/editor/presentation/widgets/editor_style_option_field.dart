import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/presentation/locked_style_preview.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_segment_picker.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_option_labels.dart';

/// 스타일 옵션 한 칸: 누르면 즉시 스타일에 반영, 무료는 자물쇠 + 누르면 미리 보기 뒤 PRO 안내 (두께·꼬리·효과 공통)
class EditorStyleOptionField<T extends Object> extends ConsumerWidget {
  const EditorStyleOptionField({
    super.key,
    required this.label,
    required this.options,
    required this.valueOf,
    required this.withValue,
    this.isLabelInline = false,
    this.isFadeToggle = false,
  });

  /// 켬·끔 선택지 (켬 문구는 바꿀 수 있음)
  static List<BsSegmentOption<bool>> toggleOptions(
    AppLocalizations texts, {
    String? enabledLabel,
  }) => <BsSegmentOption<bool>>[
    BsSegmentOption<bool>(label: texts.commonOff, value: false),
    BsSegmentOption<bool>(label: enabledLabel ?? texts.commonOn, value: true),
  ];

  /// 효과 세기 선택지 (끔 · 약하게 · 강하게)
  static List<BsSegmentOption<TrajectoryEffectLevel>> effectLevelOptions(
    AppLocalizations texts,
  ) => <BsSegmentOption<TrajectoryEffectLevel>>[
    for (final TrajectoryEffectLevel level in TrajectoryEffectLevel.values)
      BsSegmentOption<TrajectoryEffectLevel>(
        label: TrajectoryOptionLabels.toEffectLevelLabel(texts, level),
        value: level,
      ),
  ];

  final String label;
  final bool isLabelInline;
  // 자동 페이드 칸 (잠금은 canToggleFadeOut 을 따름)
  final bool isFadeToggle;
  final List<BsSegmentOption<T>> options;
  // 스타일 > 이 옵션의 현재 값
  final T Function(TrajectoryStyle style) valueOf;
  // (스타일, 새 값) > 값을 바꾼 스타일
  final TrajectoryStyle Function(TrajectoryStyle style, T value) withValue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final T selectedValue = ref.watch(
      editorProvider.select((EditorState state) => valueOf(state.style)),
    );
    final bool hasAllLineStyles = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.hasAllLineStyles,
      ),
    );
    final bool canToggleFadeOut = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.canToggleFadeOut,
      ),
    );
    final bool isLocked =
        !hasAllLineStyles && !(isFadeToggle && canToggleFadeOut);
    void apply(T nextValue) => ref
        .read(editorProvider.notifier)
        .updateStyle((TrajectoryStyle style) => withValue(style, nextValue));
    return EditorOptionField(
      label: label,
      isLabelInline: isLabelInline,
      freeName: isLocked
          ? options
                .where(
                  (BsSegmentOption<T> option) =>
                      option.value == valueOf(trajectoryPresets.first.style),
                )
                .firstOrNull
                ?.label
          : null,
      child: TrajectorySegmentPicker<T>(
        options: options,
        selectedValue: selectedValue,
        isLocked: isLocked,
        onPicked: apply,
        onLockedPicked: (T nextValue) => unawaited(
          showLockedStylePreview(
            context,
            ref,
            preview: withValue(ref.read(editorProvider).style, nextValue),
            onUnlocked: () => apply(nextValue),
          ),
        ),
      ),
    );
  }
}
