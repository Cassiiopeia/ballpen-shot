import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_draft_shot_sync.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 편집 상태의 분석 초안 타구 동작 (#314): 올리기, 최종 교체, 버림, 남김, 저장할 내용
mixin EditorDraftShotActions on Notifier<EditorState> {
  EditorDraftShotSync get draftShotSync;

  void addFlights(
    List<BallFlight> addedFlights, {
    bool shouldSelectAdded = true,
    bool shouldReplaceSameImpact = false,
  });

  void selectFlight(int? flightIndex);

  void runAsOneFlightChange(void Function() change);

  bool get hasDraftFlights => draftShotSync.hasDrafts;

  /// 분석 중 초안 타구 올리기 > 이번 분석의 첫 초안이 올라갔으면 true
  bool tryAddDraftFlights(List<BallFlight> drafts) {
    final bool hasEarlierDrafts = draftShotSync.hasDrafts;
    state = draftShotSync.addDrafts(state, drafts);
    return !hasEarlierDrafts && draftShotSync.hasDrafts;
  }

  /// 초안을 최종 타구로 교체 (되돌리기 1회), 보고 있던 초안은 같은 순간의 최종 타구를 선택
  void replaceDraftFlights(List<BallFlight> finalFlights) {
    runAsOneFlightChange(() => _replaceDrafts(finalFlights));
  }

  void _replaceDrafts(List<BallFlight> finalFlights) {
    final Duration? selectedTime = state.selectedFlight?.impactTime;
    final ({EditorState state, List<BallFlight> flightsToAdd}) replacement =
        draftShotSync.takeReplaceableDrafts(state, finalFlights);
    state = replacement.state;
    addFlights(replacement.flightsToAdd, shouldSelectAdded: false);
    if (selectedTime == null || state.selectedFlightIndex != null) return;
    final int sameMomentIndex = state.flights.indexWhere(
      (BallFlight flight) =>
          EditorDraftShotSync.isSameMoment(selectedTime, flight.impactTime),
    );
    if (sameMomentIndex >= 0) selectFlight(sameMomentIndex);
  }

  void discardDraftFlights() => state = draftShotSync.discardDrafts(state);

  void releaseDraftFlights() => state = draftShotSync.releaseDrafts(state);

  /// 샷에 저장할 내용 (shouldLeaveOutDrafts: 화면 밖 분석이 이어져 최종 결과가 따로 저장될 때)
  ShotContent contentToSave({required bool shouldLeaveOutDrafts}) =>
      shouldLeaveOutDrafts
      ? draftShotSync.toContentWithoutUntouchedDrafts(state)
      : state.currentContent;
}
