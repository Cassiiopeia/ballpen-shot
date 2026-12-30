import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';

/// 영상 위 '분석 시작'을 보일지 (#1120): 분석 전 샷 + 직접 그린 선 없음 + 대기·분석·치는 순간 지정 중 아님
/// 등급과 무관 (기다리던 영상은 PRO 를 산 뒤에도 저절로 시작하지 않고 버튼이 남음)
final editorShouldShowStartPromptProvider = Provider.autoDispose<bool>((
  Ref ref,
) {
  final String? shotId = ref.watch(
    editorSessionProvider.select((EditorSession session) => session.shotId),
  );
  if (shotId == null) return false;
  final bool isWaiting = ref.watch(
    shotLibraryProvider.select(
      (library) =>
          library.value?.findShot(shotId)?.isWaitingForAnalysis ?? false,
    ),
  );
  if (!isWaiting) return false;
  final bool isQueued = ref.watch(
    shotAnalysisProgressProvider.select(
      (Map<String, ShotAnalysisProgress> progressByShotId) =>
          progressByShotId.containsKey(shotId),
    ),
  );
  final bool hasDrawnLine = ref.watch(
    editorProvider.select(
      (EditorState state) => state.currentContent.hasDrawnLine,
    ),
  );
  final bool canAnalyze = ref.watch(
    autoTrackProvider.select(
      (AutoTrackState state) =>
          state.canAnalyze && state.status != AutoTrackStatus.analyzing,
    ),
  );
  final bool isPickingImpact = ref.watch(
    impactPickProvider.select(
      (ImpactPickState state) => state.phase != ImpactPickPhase.idle,
    ),
  );
  return !isQueued && !hasDrawnLine && canAnalyze && !isPickingImpact;
});
