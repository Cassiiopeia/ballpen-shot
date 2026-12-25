import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_number_editing.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/distance_input_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/record_distance_option_pair.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_texts.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 기록 탭 비거리 줄: 비거리 값(없으면 `입력`) + 비행 시간 켬끔 + 단위
/// 바꾸면 최종 값이 보이는 시각으로 이동
class RecordNumberOptionRow extends ConsumerStatefulWidget {
  const RecordNumberOptionRow({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  ConsumerState<RecordNumberOptionRow> createState() =>
      _RecordNumberOptionRowState();
}

class _RecordNumberOptionRowState extends ConsumerState<RecordNumberOptionRow> {
  @override
  void initState() {
    super.initState();
    // 묶음을 열 때 수치가 안 보이는 시각이면 보이는 시각으로
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealNumbers());
  }

  void _revealNumbers() {
    if (!mounted) return;
    final Duration? revealTime = EditorNumberEditing.revealTimeFor(
      ref.read(editorProvider),
      widget.playback.position.value,
    );
    if (revealTime != null) widget.playback.seekTo(revealTime);
  }

  @override
  Widget build(BuildContext context) {
    return EditorOptionPair(
      first: _buildCarryField(),
      second: _buildFlightTimeField(),
      third: const RecordDistanceUnitField(),
    );
  }

  /// 비거리 값 버튼 (대상 타구가 없으면 꺼짐)
  Widget _buildCarryField() {
    final DistanceUnit displayUnit = ref.watch(distanceUnitProvider);
    final (bool hasTargetFlight, FlightDistance? carry) = ref.watch(
      editorProvider.select(
        (EditorState state) => switch (state.targetFlightIndex) {
          final int flightIndex => (
            true,
            state.flights[flightIndex].carryDistance,
          ),
          null => (false, null),
        },
      ),
    );
    final AppLocalizations texts = AppLocalizations.of(context);
    return EditorOptionField(
      label: texts.editorCarry,
      child: BsPillButton(
        label: carry == null
            ? texts.editorEnter
            : ShotMarkerTexts.toDistanceLabel(carry, displayUnit),
        isCompact: true,
        isDense: true,
        isExpanded: true,
        onPressed: hasTargetFlight
            ? () => _editCarry(carry, displayUnit)
            : null,
      ),
    );
  }

  Widget _buildFlightTimeField() {
    final bool isFlightTimeVisible = ref.watch(
      editorProvider.select(
        (EditorState state) => state.overlay.numbers.isFlightTimeVisible,
      ),
    );
    final AppLocalizations texts = AppLocalizations.of(context);
    return EditorOptionField(
      label: texts.editorFlightTime,
      child: BsSegmentedControl<bool>(
        options: EditorStyleOptionField.toggleOptions(texts),
        selectedValue: isFlightTimeVisible,
        onChanged: (bool isVisible) {
          ref
              .read(editorProvider.notifier)
              .updateOverlay(
                (ShotOverlay overlay) => overlay.copyWith(
                  numbers: overlay.numbers.copyWith(
                    isFlightTimeVisible: isVisible,
                  ),
                ),
              );
          _revealNumbers();
        },
      ),
    );
  }

  /// 입력 시트 > 확인이면 대상 타구 비거리 바꿈
  Future<void> _editCarry(
    FlightDistance? carry,
    DistanceUnit displayUnit,
  ) async {
    final ({FlightDistance? distance})? sheetChoice =
        await DistanceInputSheet.show(
          context: context,
          title: AppLocalizations.of(context).editorCarry,
          distance: carry,
          displayUnit: displayUnit,
        );
    if (sheetChoice == null || !mounted) return;
    EditorNumberEditing.setCarryDistance(
      ref.read(editorProvider.notifier),
      ref.read(editorProvider),
      sheetChoice.distance,
    );
    _revealNumbers();
  }
}
