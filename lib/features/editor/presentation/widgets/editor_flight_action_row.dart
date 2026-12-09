import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_prediction_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_removal_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_navigator.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';

/// 타구 선택 줄: 타구 이동(이전 · "타구 1/6" · 다음) > (빈 공간) > 아이콘 3개
/// 아이콘: 자동 결과로 복원(자동 감지 타구일 때만), 이 타구로 이동, 삭제 (복원·삭제 모두 되돌리기 알림)
/// 예측을 지운 타구는 복원·이동 아이콘 자리에 "착지 예측" 버튼 (#371)
class EditorFlightActionRow extends ConsumerWidget {
  const EditorFlightActionRow({super.key, required this.playback});

  final EditorPlayback playback;

  static const String restoreAutoLabel = '자동 결과로 복원';
  static const String moveToFlightLabel = '이 타구로 이동';
  static const String removeLabel = '타구 삭제';
  static const String restorePredictionLabel = '착지 예측';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorState editorState = ref.watch(editorProvider);
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final BallFlight? flight = editorState.selectedFlight;
    if (flight == null) return const SizedBox.shrink();
    return Row(
      children: <Widget>[
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: EditorFlightNavigator(playback: playback),
          ),
        ),
        if (EditorPredictionActions.canRestore(editorNotifier, flight))
          BsPillButton(
            label: restorePredictionLabel,
            isCompact: true,
            isDense: true,
            onPressed: () =>
                EditorPredictionActions.restore(editorNotifier, editorState),
          )
        else ...<Widget>[
          if (editorNotifier.autoBaseline.of(flight) != null)
            BsIconButton(
              icon: Icons.auto_fix_high_rounded,
              semanticLabel: restoreAutoLabel,
              hasBackground: false,
              // 자동 감지 때 모습에서 바뀐 곳이 있을 때만 누를 수 있음
              onPressed: editorNotifier.autoBaseline.isEdited(flight)
                  ? () => restoreSelectedFlightToAutoWithNotice(
                      editorNotifier: editorNotifier,
                      noticeNotifier: ref.read(editorNoticeProvider.notifier),
                    )
                  : null,
            ),
          BsIconButton(
            icon: Icons.gps_fixed_rounded,
            semanticLabel: moveToFlightLabel,
            hasBackground: false,
            onPressed: () {
              final Duration? markerTime = flight.markerTime;
              if (markerTime != null) playback.seekTo(markerTime);
            },
          ),
        ],
        BsIconButton(
          icon: Icons.delete_outline_rounded,
          semanticLabel: removeLabel,
          hasBackground: false,
          isDestructive: true,
          onPressed: () => removeSelectedFlightWithNotice(
            editorNotifier: editorNotifier,
            noticeNotifier: ref.read(editorNoticeProvider.notifier),
            editorState: editorState,
          ),
        ),
      ],
    );
  }
}
