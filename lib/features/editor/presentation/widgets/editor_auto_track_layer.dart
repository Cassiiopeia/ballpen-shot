import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/auto_track_status_pill.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 자동 감지 결과를 편집기에 연결: 상태 알약 표시, 확인된 타구를 타구별 궤적으로 추가
/// 확인된 타구는 찍은 점이 없을 때만 바로 모두 적용하고, 있으면 적용 알약으로 물어봄
/// 후보는 스크러버에서 눌러 장면을 본 뒤 알약으로 궤적을 만듦
class EditorAutoTrackLayer extends ConsumerWidget {
  const EditorAutoTrackLayer({super.key, required this.playback});

  final EditorPlayback playback;

  static BallFlight _toFlight(AutoTrackCandidate candidate) =>
      BallFlight(points: candidate.points, impactTime: candidate.impactTime);

  /// 확인된 타구 모두 적용: 타구 추가(되돌리기 1회) > 첫 임팩트 시각으로 이동 > 적용 표시
  void _applyConfirmedShots(WidgetRef ref) {
    final List<AutoTrackCandidate> shots = ref
        .read(autoTrackProvider)
        .confirmedShots;
    if (shots.isEmpty) return;
    ref.read(editorProvider.notifier).addFlights(<BallFlight>[
      for (final AutoTrackCandidate shot in shots) _toFlight(shot),
    ]);
    playback.seekTo(shots.first.impactTime);
    ref.read(autoTrackProvider.notifier).markApplied();
  }

  /// 선택한 후보로 궤적 만들기: 타구 추가(되돌리기 1회) > 후보 목록에서 제거
  void _createFromSelectedPossible(WidgetRef ref) {
    final AutoTrackCandidate? possible = ref
        .read(autoTrackProvider)
        .selectedPossible;
    if (possible == null) return;
    ref.read(editorProvider.notifier).addFlights(<BallFlight>[
      _toFlight(possible),
    ]);
    ref.read(autoTrackProvider.notifier).removeSelectedPossible();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AutoTrackStatus>(
      autoTrackProvider.select((AutoTrackState state) => state.status),
      (_, AutoTrackStatus status) {
        if (status != AutoTrackStatus.awaitingApply) return;
        if (ref.read(editorProvider).hasAnyPoint) return;
        _applyConfirmedShots(ref);
      },
    );
    final AutoTrackNotifier notifier = ref.read(autoTrackProvider.notifier);
    return AutoTrackStatusPill(
      state: ref.watch(autoTrackProvider),
      onCancelPressed: notifier.cancel,
      onApplyPressed: () => _applyConfirmedShots(ref),
      onDismissPressed: notifier.dismiss,
      onCreateFromPossiblePressed: () => _createFromSelectedPossible(ref),
      onPossibleDismissPressed: () => notifier.selectPossible(null),
    );
  }
}
