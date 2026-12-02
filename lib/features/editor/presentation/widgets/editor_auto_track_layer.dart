import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/auto_track_status_pill.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/impact_candidate_panel.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 자동 감지 결과를 편집기에 연결: 상태 알약·후보 패널 표시, 후보 적용(점 교체 + 임팩트 시각으로 이동)
/// 자동 채택 결과는 찍은 점이 없을 때만 바로 적용하고, 있으면 적용 알약으로 물어봄
class EditorAutoTrackLayer extends ConsumerWidget {
  const EditorAutoTrackLayer({super.key, required this.playback});

  final EditorPlayback playback;

  /// 후보 적용: 점 목록 교체(되돌리기 1회) > 임팩트 시각으로 이동 > 적용 표시
  void _applyCandidate(WidgetRef ref, AutoTrackCandidate candidate) {
    if (candidate.points.isNotEmpty) {
      ref.read(editorProvider.notifier).replacePoints(candidate.points);
    }
    playback.seekTo(candidate.impactTime);
    ref.read(autoTrackProvider.notifier).markApplied(candidate);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AutoTrackStatus>(
      autoTrackProvider.select((AutoTrackState state) => state.status),
      (_, AutoTrackStatus status) {
        if (status != AutoTrackStatus.awaitingApply) return;
        final bool hasUserPoints = ref.read(editorProvider).points.isNotEmpty;
        if (hasUserPoints) return;
        _applyCandidate(ref, ref.read(autoTrackProvider).candidates.first);
      },
    );
    final AutoTrackState state = ref.watch(autoTrackProvider);
    final AutoTrackNotifier notifier = ref.read(autoTrackProvider.notifier);
    return AnimatedSwitcher(
      duration: BsMotion.normal,
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: state.status == AutoTrackStatus.reviewing
          ? ImpactCandidatePanel(
              candidates: state.candidates,
              onCandidatePressed: (AutoTrackCandidate candidate) =>
                  _applyCandidate(ref, candidate),
              onManualPressed: notifier.dismiss,
            )
          : AutoTrackStatusPill(
              state: state,
              onCancelPressed: notifier.cancel,
              onApplyPressed: () =>
                  _applyCandidate(ref, state.candidates.first),
              onDismissPressed: notifier.dismiss,
            ),
    );
  }
}
