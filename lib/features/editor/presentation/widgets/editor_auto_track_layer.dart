import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/auto_track_status_pill.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_impact_pick_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight_match.dart';

/// 자동 감지 결과를 편집기에 연결: 결과 알약 표시, 확인된 타구를 타구별 궤적으로 추가 (분석 중·대기·실패 표시는 EditorAnalysisIndicator)
/// 확인된 타구는 찍은 점이 없을 때만 바로 모두 적용하고, 있으면 적용 알약으로 물어봄
/// 지금 선과 같은 타구의 다른 선은 교체를 물음, 선까지 같으면 묻지 않음
/// 분석 중 초안 타구는 바로 올리고 첫 초안 시각으로 이동, 최종 결과가 손대지 않은 초안을 교체 (#314)
/// 후보는 스크러버에서 눌러 장면을 본 뒤 영상 위 타구 줄에서 궤적을 만듦
/// 편집 대상에 화면 밖 분석 연결이 있으면 그 대기·진행·결과·실패를 따라가고, 저장된 적용 대기 타구를 물어봄
/// 자동 분석이 끝났는데 궤적이 없으면 다음 할 일로 바로 (#313): 못 찾음·실패 > 치는 순간 지정, 후보만 > 첫 후보 장면
/// 고른 순간 결과: 찾음 > 바로 적용·선택 + 점 수 알림, 못 찾음 > 그 순간에서 점 이어 찍기
class EditorAutoTrackLayer extends ConsumerStatefulWidget {
  const EditorAutoTrackLayer({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  ConsumerState<EditorAutoTrackLayer> createState() =>
      _EditorAutoTrackLayerState();
}

class _EditorAutoTrackLayerState extends ConsumerState<EditorAutoTrackLayer> {
  late final EditorSession _session = ref.read(editorSessionProvider);

  AutoTrackNotifier get _autoTrackNotifier =>
      ref.read(autoTrackProvider.notifier);

  @override
  void initState() {
    super.initState();
    final EditorAnalysisLink? analysisLink = _session.analysisLink;
    if (analysisLink == null) return;
    ref.listenManual<EditorAnalysisSnapshot>(
      analysisLink.snapshot,
      _onAnalysisSnapshotChanged,
    );
    // 첫 화면을 그린 뒤 반영 (그리는 중에는 상태를 바꿀 수 없음)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showAnalysisAtOpen(ref.read(analysisLink.snapshot));
    });
  }

  /// 편집기를 열 때: 대기·분석 중이면 그 표시, 아니면 적용 대기 타구와 이번 실행에서 찾은 후보 표시
  void _showAnalysisAtOpen(EditorAnalysisSnapshot snapshot) {
    if (snapshot.isActive) {
      _showActiveAnalysis(snapshot);
      return;
    }
    final String? analysisVideoPath = _session.analysisVideoPath;
    final AutoTrackResult storedResult = AutoTrackFlightMapper.toStoredResult(
      pendingFlights: _session.pendingFlights,
      finishedResult: snapshot.autoTrackResult,
    );
    final bool hasStoredResult =
        storedResult.confirmedShots.isNotEmpty ||
        storedResult.possibleShots.isNotEmpty;
    if (analysisVideoPath == null || !hasStoredResult) return;
    _autoTrackNotifier.useFinishedResult(analysisVideoPath, storedResult);
  }

  /// 화면 밖 분석 변화 반영: 대기·진행 > 그 표시, 열려 있는 동안 끝남 > 결과, 실패 > 사유 카드, 취소됨 > 표시 내림
  void _onAnalysisSnapshotChanged(
    EditorAnalysisSnapshot? previous,
    EditorAnalysisSnapshot next,
  ) {
    if (next.isActive) {
      _showActiveAnalysis(next);
      return;
    }
    if (!(previous?.isActive ?? false)) return;
    final String? analysisVideoPath = _session.analysisVideoPath;
    final AutoTrackResult? autoTrackResult = next.autoTrackResult;
    switch (next.phase) {
      case EditorAnalysisPhase.finished
          when analysisVideoPath != null && autoTrackResult != null:
        _autoTrackNotifier.useFinishedResult(
          analysisVideoPath,
          autoTrackResult,
        );
      case EditorAnalysisPhase.failed:
        _autoTrackNotifier.showExternalFailure(next.failureReason);
      default:
        _autoTrackNotifier.cancel();
    }
  }

  /// 화면 밖 분석의 대기 또는 진행 표시
  void _showActiveAnalysis(EditorAnalysisSnapshot snapshot) {
    _autoTrackNotifier.showExternalProgress(
      snapshot.progress,
      waitingAheadCount: snapshot.phase == EditorAnalysisPhase.waiting
          ? snapshot.waitingAheadCount
          : null,
      remainingJobCount: snapshot.remainingJobCount,
      draftShots: snapshot.draftShots,
    );
  }

  /// 확인된 타구를 적용하지 않고 닫음: 저장된 적용 대기 타구도 버림
  void _onDismissPressed() {
    _autoTrackNotifier.dismiss();
    final String? shotId = _session.shotId;
    if (shotId == null || _session.analysisLink == null) return;
    ref.read(shotAnalysisRecorderProvider).discardPendingFlights(shotId);
  }

  /// 지금 선과 다른 확인된 타구 (선까지 같은 것은 묻지 않음)
  List<BallFlight> _toOfferedFlights(
    List<AutoTrackCandidate> shots,
    List<BallFlight> currentFlights,
  ) => <BallFlight>[
    for (final BallFlight flight in AutoTrackFlightMapper.toFlights(shots))
      if (!currentFlights.any(flight.isSameLineAs)) flight,
  ];

  /// 확인된 타구 적용: 같은 타구는 교체, 나머지는 추가(되돌리기 1회, 선택은 하지 않음) > 첫 타구의 완성 선 장면 > 적용 표시
  void _applyConfirmedShots() {
    final List<BallFlight> flights = _toOfferedFlights(
      ref.read(autoTrackProvider).confirmedShots,
      ref.read(editorProvider).flights,
    );
    if (flights.isEmpty) return;
    ref
        .read(editorProvider.notifier)
        .addFlights(
          flights,
          shouldSelectAdded: false,
          shouldReplaceSameImpact: true,
        );
    _selectLoneStartFlight();
    widget.playback.showCompleteLine(flights.first);
    _autoTrackNotifier.markApplied();
  }

  /// 초안을 올려 둔 분석의 최종 결과: 초안 교체 (보고 있는 시각은 그대로) > 적용 표시
  void _applyOverDrafts() {
    ref
        .read(editorProvider.notifier)
        .replaceDraftFlights(
          AutoTrackFlightMapper.toFlights(
            ref.read(autoTrackProvider).confirmedShots,
          ),
        );
    _selectLoneStartFlight();
    _autoTrackNotifier.markApplied();
  }

  /// 시작점만 찾은 타구 하나뿐이면 선택: 선이 없어도 점 손잡이·착지점 안내가 보이고 길게 눌러 추가 가능 (#654)
  void _selectLoneStartFlight() {
    final EditorState state = ref.read(editorProvider);
    if (state.selectedFlight != null || state.flights.length != 1) return;
    if (state.flights.single.points.length != 1) return;
    ref.read(editorProvider.notifier).selectFlight(0);
  }

  /// 초안 맞춤: 새 초안 올리기, 확인된 타구 없이 끝남 > 버림, 취소·실패·순간 고르기 > 일반 타구로 남김
  /// 확인된 타구로 끝나는 경우(awaitingApply)는 적용에서 처리
  void _syncDraftShots(AutoTrackState previous, AutoTrackState next) {
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    if (next.pickedImpactTime != null) {
      editorNotifier.releaseDraftFlights();
    } else if (next.status == AutoTrackStatus.analyzing) {
      if (identical(previous.draftShots, next.draftShots) ||
          next.draftShots.isEmpty) {
        return;
      }
      final List<BallFlight> draftFlights = AutoTrackFlightMapper.toFlights(
        next.draftShots,
      );
      if (editorNotifier.tryAddDraftFlights(draftFlights)) {
        widget.playback.showCompleteLine(draftFlights.first);
      }
    } else if (previous.status == AutoTrackStatus.analyzing &&
        next.status != AutoTrackStatus.awaitingApply) {
      final bool isFinishedWithoutShots =
          next.notice == AutoTrackNotice.notFound ||
          next.notice == AutoTrackNotice.possiblesMarked;
      isFinishedWithoutShots
          ? editorNotifier.discardDraftFlights()
          : editorNotifier.releaseDraftFlights();
    }
  }

  /// 고른 순간에서 찾은 타구 적용: 추가 + 선택(점 손잡이 보임) > 첫 타구의 완성 선 장면 > 점 수 알림 > 고르기 끝 > 다시 찾기 결과 셈
  void _applyPickedShots() {
    final List<AutoTrackCandidate> shots = ref
        .read(autoTrackProvider)
        .confirmedShots;
    if (shots.isEmpty) return;
    final List<BallFlight> flights = AutoTrackFlightMapper.toFlights(shots);
    ref.read(editorProvider.notifier).addFlights(flights);
    widget.playback.showCompleteLine(flights.first);
    _autoTrackNotifier.markApplied();
    ref.read(impactPickProvider.notifier).finish();
    final String? shotId = _session.shotId;
    if (shotId == null) return;
    unawaited(
      ref.read(shotAnalysisRecorderProvider).recordRefindResult(shotId),
    );
  }

  /// 분석 끝 > 다음 할 일 (실패로 바뀜, 못 찾음·후보 알림이 새로 뜸, 화면 밖 결과 포함)
  void _onAnalysisOutcomeChanged(AutoTrackState previous, AutoTrackState next) {
    final bool hasNewNotice = previous.notice != next.notice;
    final bool hasNewFailure =
        previous.status != AutoTrackStatus.failed &&
        next.status == AutoTrackStatus.failed;
    if (!hasNewNotice && !hasNewFailure) return;
    final Duration? pickedTime = next.pickedImpactTime;
    if (pickedTime != null) {
      if (next.notice == AutoTrackNotice.notFound) {
        _startPlacingPoints(pickedTime);
      }
      return;
    }
    if (ref.read(editorProvider).hasAnyPoint) return;
    if (hasNewFailure &&
        !ImpactPickNotifier.isVideoUnreadable(next.failureReason)) {
      _startPicking(ImpactPickEntry.afterAutoFailed);
    } else if (next.notice == AutoTrackNotice.notFound) {
      _autoTrackNotifier.clearNotice();
      _startPicking(ImpactPickEntry.afterAutoNotFound);
    } else if (next.notice == AutoTrackNotice.possiblesMarked &&
        next.possibleShots.isNotEmpty) {
      _autoTrackNotifier.selectPossible(0);
      widget.playback.seekTo(next.possibleShots.first.impactTime);
    }
  }

  void _startPicking(ImpactPickEntry entry) => startImpactPicking(
    editorNotifier: ref.read(editorProvider.notifier),
    autoTrackNotifier: _autoTrackNotifier,
    impactPickNotifier: ref.read(impactPickProvider.notifier),
    entry: entry,
  );

  /// 고른 순간에서도 못 찾음: 빈 새 타구 선택 > 고른 시각으로 > 점 이어 찍기
  void _startPlacingPoints(Duration pickedTime) {
    ref.read(editorProvider.notifier).addEmptyFlight();
    widget.playback.seekTo(pickedTime);
    ref.read(impactPickProvider.notifier).startPlacingPoints();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AutoTrackStatus>(
      autoTrackProvider.select((AutoTrackState state) => state.status),
      (_, AutoTrackStatus status) {
        if (status != AutoTrackStatus.awaitingApply) return;
        if (ref.read(autoTrackProvider).pickedImpactTime != null) {
          _applyPickedShots();
          return;
        }
        if (ref.read(editorProvider.notifier).hasDraftFlights) {
          _applyOverDrafts();
          return;
        }
        final EditorState editorState = ref.read(editorProvider);
        if (!editorState.hasAnyPoint) {
          _applyConfirmedShots();
          return;
        }
        // 지금 선과 전부 같으면 묻지 않고 닫음
        final List<AutoTrackCandidate> shots = ref
            .read(autoTrackProvider)
            .confirmedShots;
        if (_toOfferedFlights(shots, editorState.flights).isEmpty) {
          _onDismissPressed();
        }
      },
    );
    ref.listen<AutoTrackState>(autoTrackProvider, (
      AutoTrackState? previous,
      AutoTrackState next,
    ) {
      // 영상 전체 분석을 다시 시작하면 고르기·점 이어 찍기는 끝
      if (next.status == AutoTrackStatus.analyzing &&
          next.pickedImpactTime == null) {
        ref.read(impactPickProvider.notifier).finish();
      }
      if (previous == null) return;
      // 버린 초안이 다음 할 일 판단에 남지 않게 먼저 맞춤
      _syncDraftShots(previous, next);
      _onAnalysisOutcomeChanged(previous, next);
    });
    final AutoTrackState autoTrackState = ref.watch(autoTrackProvider);
    final List<BallFlight> currentFlights = ref.watch(
      editorProvider.select((EditorState state) => state.flights),
    );
    final List<BallFlight> offeredFlights =
        autoTrackState.status == AutoTrackStatus.awaitingApply
        ? _toOfferedFlights(autoTrackState.confirmedShots, currentFlights)
        : const <BallFlight>[];
    return AutoTrackStatusPill(
      state: autoTrackState,
      offeredCount: offeredFlights.length,
      isReplacement:
          offeredFlights.isNotEmpty &&
          offeredFlights.every(
            (BallFlight offered) => currentFlights.any(offered.isSameImpactAs),
          ),
      onApplyPressed: _applyConfirmedShots,
      onDismissPressed: _onDismissPressed,
    );
  }
}
