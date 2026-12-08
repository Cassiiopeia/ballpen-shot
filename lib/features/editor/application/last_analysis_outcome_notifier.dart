import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome.dart';

final lastAnalysisOutcomeProvider =
    NotifierProvider.autoDispose<
      LastAnalysisOutcomeNotifier,
      LastAnalysisOutcome?
    >(LastAnalysisOutcomeNotifier.new);

/// 편집 중인 대상의 지난 분석 결과: 열 때 기록 > 분석이 끝날 때마다 갱신 (취소는 그대로)
class LastAnalysisOutcomeNotifier extends Notifier<LastAnalysisOutcome?> {
  @override
  LastAnalysisOutcome? build() {
    ref.listen<AutoTrackState>(autoTrackProvider, _onAutoTrackChanged);
    return ref.watch(editorSessionProvider).lastAnalysisOutcome;
  }

  /// 분석 중 > 끝: 실패, 적용 대기(타구), 후보 알림, 못 찾음 알림만 반영 (고른 타격 순간 분석은 영상 전체 결과가 아니라 제외)
  void _onAutoTrackChanged(AutoTrackState? previous, AutoTrackState next) {
    if (previous?.status != AutoTrackStatus.analyzing) return;
    if (previous?.pickedImpactTime != null) return;
    final LastAnalysisOutcome? finishedOutcome = switch (next.status) {
      AutoTrackStatus.failed => LastAnalysisOutcome.failed,
      AutoTrackStatus.awaitingApply => LastAnalysisOutcome(
        LastAnalysisOutcomeKind.shotsFound,
        count: next.confirmedShots.length,
      ),
      AutoTrackStatus.idle => switch (next.notice) {
        AutoTrackNotice.possiblesMarked => LastAnalysisOutcome(
          LastAnalysisOutcomeKind.possiblesOnly,
          count: next.noticeCount,
        ),
        AutoTrackNotice.notFound => LastAnalysisOutcome.notFound,
        AutoTrackNotice.none ||
        AutoTrackNotice.shotsApplied ||
        AutoTrackNotice.pickedPointsFound => null,
      },
      AutoTrackStatus.analyzing => null,
    };
    if (finishedOutcome != null) state = finishedOutcome;
  }
}
