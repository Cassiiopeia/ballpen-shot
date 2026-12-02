import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_removal_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/flight_numbering.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_line.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_list_sheet.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 타구 선택 동작 줄: 이름("타구 2 · 0:13") > 삭제, 자동으로 되돌리기(자동 감지 타구일 때만), 이 타구로 이동
/// 타구가 둘 이상이면 이름을 눌러 타구 목록에서 고름
class EditorFlightActionRow extends ConsumerWidget {
  const EditorFlightActionRow({super.key, required this.playback});

  final EditorPlayback playback;

  static const String removeLabel = '삭제';
  static const String restoreAutoLabel = '자동으로 되돌리기';
  static const String moveToFlightLabel = '이 타구로 이동';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorState editorState = ref.watch(editorProvider);
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final int? flightIndex = editorState.selectedFlightIndex;
    final BallFlight? flight = editorState.selectedFlight;
    final int? flightNumber = flightIndex == null
        ? null
        : FlightNumbering.numberOf(editorState.flights, flightIndex);
    if (flight == null || flightNumber == null) return const SizedBox.shrink();
    return EditorContextLine(
      isScrollable: true,
      children: <Widget>[
        _buildName(context, editorState, editorNotifier, flightNumber, flight),
        BsPillButton(
          label: removeLabel,
          isCompact: true,
          isDense: true,
          isDestructive: true,
          onPressed: () => removeSelectedFlightWithNotice(
            editorNotifier: editorNotifier,
            noticeNotifier: ref.read(editorNoticeProvider.notifier),
            editorState: editorState,
          ),
        ),
        if (editorNotifier.autoBaseline.of(flight) != null)
          BsPillButton(
            label: restoreAutoLabel,
            isCompact: true,
            isDense: true,
            // 자동 감지 때 모습에서 바뀐 곳이 있을 때만 누를 수 있음
            onPressed: editorNotifier.autoBaseline.isEdited(flight)
                ? editorNotifier.restoreSelectedFlightToAuto
                : null,
          ),
        BsPillButton(
          label: moveToFlightLabel,
          isCompact: true,
          isDense: true,
          onPressed: () {
            final Duration? markerTime = flight.markerTime;
            if (markerTime != null) playback.seekTo(markerTime);
          },
        ),
      ],
    );
  }

  /// 이름: 타구가 하나면 글자만, 둘 이상이면 눌러 목록 열기
  Widget _buildName(
    BuildContext context,
    EditorState editorState,
    EditorNotifier editorNotifier,
    int flightNumber,
    BallFlight flight,
  ) {
    final String name =
        '${FlightNumbering.toName(flightNumber)}'
        ' · ${PlaybackTimeFormatter.formatWholeSeconds(flight.markerTime ?? Duration.zero)}';
    final bool hasMultipleFlights =
        editorState.flights
            .where((BallFlight other) => other.markerTime != null)
            .length >
        1;
    if (!hasMultipleFlights) {
      return Padding(
        padding: const EdgeInsets.only(right: BsSpacing.sm),
        child: Text(
          name,
          maxLines: 1,
          style: BsTypography.label.copyWith(color: BsColors.textSecondary),
        ),
      );
    }
    return BsPillButton(
      label: name,
      icon: Icons.unfold_more_rounded,
      isCompact: true,
      isDense: true,
      isTextOnly: true,
      onPressed: () => _pickFlight(context, editorState, editorNotifier),
    );
  }

  /// 타구 목록에서 고른 타구 선택 (선택만 하고 이동은 하지 않음)
  Future<void> _pickFlight(
    BuildContext context,
    EditorState editorState,
    EditorNotifier editorNotifier,
  ) async {
    final int? pickedFlightIndex = await EditorFlightListSheet.show(
      context: context,
      flights: editorState.flights,
      selectedFlightIndex: editorState.selectedFlightIndex,
    );
    if (pickedFlightIndex == null) return;
    editorNotifier.selectFlight(pickedFlightIndex);
  }
}
