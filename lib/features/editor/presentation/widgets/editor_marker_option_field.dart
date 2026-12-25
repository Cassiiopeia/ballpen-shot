import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';

/// 표식 옵션 한 칸 (기록 탭): 값 전체를 한 줄에 보여 주고 누르면 바로 표식 설정에 반영 (되돌리기 1회)
class EditorMarkerOptionField<T> extends ConsumerWidget {
  const EditorMarkerOptionField({
    super.key,
    required this.label,
    required this.options,
    required this.valueOf,
    required this.withValue,
    this.onSelected,
    this.isLabelInline = false,
  });

  final String label;
  final bool isLabelInline;
  final List<BsSegmentOption<T>> options;
  // 표식 설정 > 이 옵션의 현재 값
  final T Function(ShotMarkerSettings markers) valueOf;
  // (표식 설정, 새 값) > 값을 바꾼 설정
  final ShotMarkerSettings Function(ShotMarkerSettings markers, T value)
  withValue;
  // 반영 뒤 (숨은 표식이 보이는 시각으로 옮기기 등)
  final ValueChanged<T>? onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final T selectedValue = ref.watch(
      editorProvider.select(
        (EditorState state) => valueOf(state.overlay.markers),
      ),
    );
    return EditorOptionField(
      label: label,
      isLabelInline: isLabelInline,
      child: BsSegmentedControl<T>(
        options: options,
        selectedValue: selectedValue,
        onChanged: (T nextValue) {
          ref
              .read(editorProvider.notifier)
              .updateOverlay(
                (ShotOverlay overlay) => overlay.copyWith(
                  markers: withValue(overlay.markers, nextValue),
                ),
              );
          onSelected?.call(nextValue);
        },
      ),
    );
  }
}
