import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/auto_track_status_pill.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 자동 감지 결과를 편집기에 연결: 상태 알약 표시, 확인된 타구를 타구별 궤적으로 추가
/// 확인된 타구는 찍은 점이 없을 때만 바로 모두 적용하고, 있으면 적용 알약으로 물어봄
/// 후보는 스크러버에서 눌러 장면을 본 뒤 알약으로 궤적을 만듦
/// 편집 대상에 화면 밖 분석 연결이 있으면 그 진행·결과·실패를 따라가고, 저장된 적용 대기 타구를 물어봄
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

  /// 편집기를 열 때: 분석 중이면 진행 표시, 아니면 적용 대기 타구와 이번 실행에서 찾은 후보 표시
  void _showAnalysisAtOpen(EditorAnalysisSnapshot snapshot) {
    if (snapshot.isActive) {
      _autoTrackNotifier.showExternalProgress(
        snapshot.stage,
        snapshot.progress,
      );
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

  /// 화면 밖 분석 변화 반영: 진행 > 진행 표시, 열려 있는 동안 끝남 > 결과, 실패 > 알림, 취소됨 > 표시 내림
  void _onAnalysisSnapshotChanged(
    EditorAnalysisSnapshot? previous,
    EditorAnalysisSnapshot next,
  ) {
    if (next.isActive) {
      _autoTrackNotifier.showExternalProgress(next.stage, next.progress);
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
        _autoTrackNotifier.showExternalFailure();
      default:
        _autoTrackNotifier.cancel();
    }
  }

  /// 분석 취소: 화면 안 분석과 화면 밖 분석 모두
  void _onCancelPressed() {
    _autoTrackNotifier.cancel();
    _session.analysisLink?.cancelAnalysis();
  }

  /// 확인된 타구를 적용하지 않고 닫음: 저장된 적용 대기 타구도 버림
  void _onDismissPressed() {
    _autoTrackNotifier.dismiss();
    final String? shotId = _session.shotId;
    if (shotId == null || _session.analysisLink == null) return;
    ref.read(shotAnalysisRecorderProvider).discardPendingFlights(shotId);
  }

  /// 확인된 타구 모두 적용: 타구 추가(되돌리기 1회) > 첫 임팩트 시각으로 이동 > 적용 표시
  void _applyConfirmedShots() {
    final List<AutoTrackCandidate> shots = ref
        .read(autoTrackProvider)
        .confirmedShots;
    if (shots.isEmpty) return;
    ref
        .read(editorProvider.notifier)
        .addFlights(AutoTrackFlightMapper.toFlights(shots));
    widget.playback.seekTo(shots.first.impactTime);
    _autoTrackNotifier.markApplied();
  }

  /// 선택한 후보로 궤적 만들기: 타구 추가(되돌리기 1회) > 후보 목록에서 제거
  void _createFromSelectedPossible() {
    final AutoTrackCandidate? possible = ref
        .read(autoTrackProvider)
        .selectedPossible;
    if (possible == null) return;
    ref.read(editorProvider.notifier).addFlights(<BallFlight>[
      AutoTrackFlightMapper.toFlight(possible),
    ]);
    _autoTrackNotifier.removeSelectedPossible();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AutoTrackStatus>(
      autoTrackProvider.select((AutoTrackState state) => state.status),
      (_, AutoTrackStatus status) {
        if (status != AutoTrackStatus.awaitingApply) return;
        if (ref.read(editorProvider).hasAnyPoint) return;
        _applyConfirmedShots();
      },
    );
    return AutoTrackStatusPill(
      state: ref.watch(autoTrackProvider),
      onCancelPressed: _onCancelPressed,
      onApplyPressed: _applyConfirmedShots,
      onDismissPressed: _onDismissPressed,
      onCreateFromPossiblePressed: _createFromSelectedPossible,
      onPossibleDismissPressed: () => _autoTrackNotifier.selectPossible(null),
    );
  }
}
