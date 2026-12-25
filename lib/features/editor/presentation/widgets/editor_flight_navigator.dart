import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_list_sheet.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 타구 이동 (타구 줄 왼쪽): 이전 타구 · "타구 1/3"(선택 없으면 "타구 3개", 누르면 목록) · 다음 타구
/// 고르면 그 타구 선택 + 임팩트 시각으로 이동, 고를 타구가 둘 이상일 때만 보임, 폭이 모자라면 이름을 줄임
class EditorFlightNavigator extends ConsumerWidget {
  const EditorFlightNavigator({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorState editorState = ref.watch(editorProvider);
    final List<int> flightIndices = <int>[
      for (final (int flightIndex, BallFlight flight)
          in editorState.flights.indexed)
        if (flight.markerTime != null) flightIndex,
    ];
    if (flightIndices.length < 2) return const SizedBox.shrink();
    // 선택 없음 > 첫 타구 앞(-1)으로 보고 다음이 1번
    final int position = flightIndices.indexOf(
      editorState.selectedFlightIndex ?? -1,
    );
    void moveTo(int targetPosition) =>
        _selectFlight(ref, editorState.flights, flightIndices[targetPosition]);
    final AppLocalizations texts = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // 타구가 하나면 옮겨 갈 곳이 없어 화살표 숨김
        if (flightIndices.length > 1)
          BsIconButton(
            icon: Icons.chevron_left_rounded,
            semanticLabel: texts.editorPreviousShot,
            hasBackground: false,
            onPressed: position > 0 ? () => moveTo(position - 1) : null,
          ),
        Flexible(
          child: BsPillButton(
            label: position < 0
                ? texts.analysisStatusShotCount(flightIndices.length)
                : texts.editorShotPosition(position + 1, flightIndices.length),
            isCompact: true,
            // 좁은 화면·큰 글자에서도 타구 번호가 다 보이게
            isDense: true,
            // 영상 위 알약 안에서 알약이 겹쳐 보이지 않게
            hasBackground: false,
            shouldShrinkLabel: true,
            onPressed: () => _pickFromList(context, ref, editorState),
          ),
        ),
        if (flightIndices.length > 1) ...<Widget>[
          const SizedBox(width: BsSpacing.xs),
          BsIconButton(
            icon: Icons.chevron_right_rounded,
            semanticLabel: texts.editorNextShot,
            hasBackground: false,
            onPressed: position < flightIndices.length - 1
                ? () => moveTo(position + 1)
                : null,
          ),
        ],
      ],
    );
  }

  void _selectFlight(WidgetRef ref, List<BallFlight> flights, int flightIndex) {
    ref.read(editorProvider.notifier).selectFlight(flightIndex);
    final Duration? markerTime = flights[flightIndex].markerTime;
    if (markerTime != null) playback.seekTo(markerTime);
  }

  Future<void> _pickFromList(
    BuildContext context,
    WidgetRef ref,
    EditorState editorState,
  ) async {
    final int? pickedFlightIndex = await EditorFlightListSheet.show(
      context: context,
      flights: editorState.flights,
      selectedFlightIndex: editorState.selectedFlightIndex,
    );
    if (pickedFlightIndex == null) return;
    if (pickedFlightIndex == EditorFlightListSheet.newFlightChoice) {
      ref.read(editorProvider.notifier).addEmptyFlight();
      return;
    }
    _selectFlight(ref, ref.read(editorProvider).flights, pickedFlightIndex);
  }
}
