import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_target_editing.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/distance_input_sheet.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_texts.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_option_labels.dart';

/// 기록 탭 거리 줄: 거리 값(없으면 `입력`, 누르면 입력 시트) + 보여 줄 단위(미터·야드)
class RecordDistanceOptionPair extends ConsumerWidget {
  const RecordDistanceOptionPair({super.key, required this.onDistanceChanged});

  // 거리 반영 뒤 (숨은 표식이 보이는 시각으로 옮기기)
  final VoidCallback onDistanceChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DistanceUnit displayUnit = ref.watch(distanceUnitProvider);
    return EditorOptionPair(
      first: _buildDistanceField(context, ref, displayUnit),
      second: const RecordDistanceUnitField(),
    );
  }

  /// 거리 값 버튼 (대상 타구가 없으면 꺼짐)
  Widget _buildDistanceField(
    BuildContext context,
    WidgetRef ref,
    DistanceUnit displayUnit,
  ) {
    final (bool hasTargetFlight, FlightDistance? distance) = ref.watch(
      editorProvider.select(
        (EditorState state) => switch (state.targetFlightIndex) {
          final int flightIndex => (
            true,
            state.flights[flightIndex].targetDistance,
          ),
          null => (false, null),
        },
      ),
    );
    final AppLocalizations texts = AppLocalizations.of(context);
    return EditorOptionField(
      label: texts.editorTargetDistance,
      child: BsPillButton(
        label: distance == null
            ? texts.editorEnter
            : ShotMarkerTexts.toDistanceLabel(distance, displayUnit),
        isCompact: true,
        isDense: true,
        isExpanded: true,
        onPressed: hasTargetFlight
            ? () => _editDistance(context, ref, distance, displayUnit)
            : null,
      ),
    );
  }

  /// 거리 시트 > 확인이면 대상 타구 거리 바꿈 (되돌리기 1회)
  Future<void> _editDistance(
    BuildContext context,
    WidgetRef ref,
    FlightDistance? distance,
    DistanceUnit displayUnit,
  ) async {
    final ({FlightDistance? distance})? sheetChoice =
        await DistanceInputSheet.show(
          context: context,
          title: AppLocalizations.of(context).editorTargetDistanceTitle,
          distance: distance,
          displayUnit: displayUnit,
        );
    if (sheetChoice == null || !context.mounted) return;
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    EditorTargetEditing.setTargetDistance(
      editorNotifier,
      ref.read(editorProvider),
      sheetChoice.distance,
      shouldRecordUndo: true,
    );
    onDistanceChanged();
  }
}

/// 보여 줄 거리 단위 칸 (거리·비거리 줄 공용, 설정 화면과 같은 값)
class RecordDistanceUnitField extends ConsumerWidget {
  const RecordDistanceUnitField({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return EditorOptionField(
      label: texts.editorUnits,
      child: BsSegmentedControl<DistanceUnit>(
        options: <BsSegmentOption<DistanceUnit>>[
          for (final DistanceUnit unit in DistanceUnit.values)
            BsSegmentOption<DistanceUnit>(
              label: ShotOptionLabels.toUnitLabel(texts, unit),
              value: unit,
            ),
        ],
        selectedValue: ref.watch(distanceUnitProvider),
        onChanged: ref.read(distanceUnitProvider.notifier).selectUnit,
      ),
    );
  }
}
