import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_memory_pause_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/features/editor/application/editor_impact_pick_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_situation.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_line.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_row.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 치는 순간 지정 타구 줄 4가지
/// 궤적 없음(분석 가능): (못 찾았으면 안내) > 점 찍기 > 치는 순간 지정 / 고르기: 안내 > 취소, 여기서 분석
/// 고른 순간 분석 중: 진행 궤적 > 단계 · 진행률 > 취소 / 점 이어 찍기: 안내 · 점 수 > 점 찍기 끝
class EditorImpactPickRow extends ConsumerWidget {
  const EditorImpactPickRow({
    super.key,
    required this.playback,
    required this.situation,
  });

  final EditorPlayback playback;
  final EditorSituation situation;

  static const String pickHint = '공이 맞기 직전에 멈춰 주세요';
  static const String notFoundPickHint = '타구를 못 찾았어요';
  static const String analyzeHereLabel = '여기서 분석';
  static const String placingHint = '공을 눌러 점을 찍어 주세요';
  static const String finishPlacingLabel = '점 찍기 끝';
  static const String _notFoundHint = '타구를 못 찾았어요';
  // 점 찍기 버튼이 처음 놓는 위치 (영상 정중앙, 놓은 뒤 손잡이로 옮김)
  static const Offset _videoCenter = Offset(0.5, 0.5);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AutoTrackNotifier autoTrackNotifier = ref.read(
      autoTrackProvider.notifier,
    );
    final ImpactPickNotifier impactPickNotifier = ref.read(
      impactPickProvider.notifier,
    );
    return switch (situation) {
      EditorSituation.noTrajectory => _buildNoTrajectoryRow(
        ref,
        autoTrackNotifier,
        impactPickNotifier,
      ),
      EditorSituation.analyzingPickedImpact => _buildAnalyzingRow(
        ref.watch(autoTrackProvider),
        autoTrackNotifier,
        impactPickNotifier,
        isPaused: ref.watch(isAnalysisPausedForMemoryProvider),
      ),
      EditorSituation.placingPoints => _buildPlacingRow(
        ref.watch(editorProvider.select((state) => state.points.length)),
        ref.read(editorProvider.notifier),
        impactPickNotifier,
      ),
      _ => _buildPickingRow(
        ref,
        ref.watch(impactPickProvider).entry,
        autoTrackNotifier,
        impactPickNotifier,
      ),
    };
  }

  /// (지난 분석이 못 찾았으면 안내) > 점 찍기 > 치는 순간 지정(주 버튼), 재생 중에는 재생 안내만
  Widget _buildNoTrajectoryRow(
    WidgetRef ref,
    AutoTrackNotifier autoTrackNotifier,
    ImpactPickNotifier impactPickNotifier,
  ) {
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final LastAnalysisOutcomeKind? lastOutcomeKind = ref.watch(
      lastAnalysisOutcomeProvider.select(
        (LastAnalysisOutcome? outcome) => outcome?.kind,
      ),
    );
    final bool hasMissedShots =
        lastOutcomeKind == LastAnalysisOutcomeKind.notFound ||
        lastOutcomeKind == LastAnalysisOutcomeKind.failed ||
        lastOutcomeKind == LastAnalysisOutcomeKind.possiblesOnly;
    return ValueListenableBuilder<bool>(
      valueListenable: playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        if (isPlaying) {
          return EditorContextLine(
            children: <Widget>[_buildHint(EditorContextRow.playingHint)],
          );
        }
        return EditorContextLine(
          children: <Widget>[
            if (hasMissedShots) _buildHint(_notFoundHint) else const Spacer(),
            BsPillButton(
              label: EditorContextRow.addPointLabel,
              isCompact: true,
              onPressed: () => editorNotifier.addOrReplacePoint(
                playback.position.value,
                _videoCenter,
              ),
            ),
            BsPillButton(
              label: BsLabels.pickImpactMoment,
              isCompact: true,
              isPrimary: true,
              onPressed: () => startImpactPicking(
                editorNotifier: editorNotifier,
                autoTrackNotifier: autoTrackNotifier,
                impactPickNotifier: impactPickNotifier,
              ),
            ),
          ],
        );
      },
    );
  }

  /// 안내 > 취소(글자), 여기서 분석(주 버튼)
  Widget _buildPickingRow(
    WidgetRef ref,
    ImpactPickEntry entry,
    AutoTrackNotifier autoTrackNotifier,
    ImpactPickNotifier impactPickNotifier,
  ) {
    return EditorContextLine(
      children: <Widget>[
        _buildHint(
          entry == ImpactPickEntry.afterAutoNotFound
              ? notFoundPickHint
              : pickHint,
        ),
        BsPillButton(
          label: BsLabels.cancel,
          isCompact: true,
          isTextOnly: true,
          onPressed: impactPickNotifier.finish,
        ),
        BsPillButton(
          label: analyzeHereLabel,
          isCompact: true,
          isPrimary: true,
          onPressed: () => unawaited(
            _analyzeHereAfterLimitCheck(
              ref,
              autoTrackNotifier,
              impactPickNotifier,
            ),
          ),
        ),
      ],
    );
  }

  /// 고른 순간 분석도 타구 다시 찾기 1회로 셈
  Future<void> _analyzeHereAfterLimitCheck(
    WidgetRef ref,
    AutoTrackNotifier autoTrackNotifier,
    ImpactPickNotifier impactPickNotifier,
  ) async {
    final Duration pickedTime = playback.position.value;
    final String? shotId = ref.read(editorSessionProvider).shotId;
    if (shotId != null && !await confirmRefind(ref.context, ref, shotId)) {
      return;
    }
    analyzeAtPickedImpact(
      pickedTime: pickedTime,
      autoTrackNotifier: autoTrackNotifier,
      impactPickNotifier: impactPickNotifier,
    );
  }

  /// 진행 궤적 > "공 찾는 중 · 42%" > 취소(글자, 다시 고르기)
  Widget _buildAnalyzingRow(
    AutoTrackState autoTrackState,
    AutoTrackNotifier autoTrackNotifier,
    ImpactPickNotifier impactPickNotifier, {
    required bool isPaused,
  }) {
    // 메모리를 기다리는 동안은 궤적 대신 일시정지 표시
    return EditorContextLine(
      children: <Widget>[
        if (isPaused)
          const Icon(
            Icons.pause_circle_outline_rounded,
            size: BsSizes.iconSmall,
            color: BsColors.textSecondary,
          )
        else
          AnalysisTrajectoryMark(fraction: autoTrackState.progress.fraction),
        _buildHint(
          isPaused
              ? AutoTrackStatusLabels.formatPausedProgress(
                  autoTrackState.progress,
                )
              : AutoTrackStatusLabels.formatAnalyzing(autoTrackState.progress),
        ),
        BsPillButton(
          label: BsLabels.cancel,
          isCompact: true,
          isTextOnly: true,
          onPressed: () => cancelPickedImpactAnalysis(
            autoTrackNotifier: autoTrackNotifier,
            impactPickNotifier: impactPickNotifier,
          ),
        ),
      ],
    );
  }

  /// "공을 눌러 점을 찍어 주세요 / 점 2개" > 점 찍기 끝(주 버튼)
  Widget _buildPlacingRow(
    int pointCount,
    EditorNotifier editorNotifier,
    ImpactPickNotifier impactPickNotifier,
  ) {
    return EditorContextLine(
      children: <Widget>[
        _buildHint('$placingHint\n점 $pointCount개'),
        BsPillButton(
          label: finishPlacingLabel,
          isCompact: true,
          isPrimary: true,
          onPressed: () {
            editorNotifier.selectPoint(null);
            impactPickNotifier.finish();
          },
        ),
      ],
    );
  }

  Widget _buildHint(String message) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: BsSpacing.sm),
        child: Text(
          message,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
        ),
      ),
    );
  }
}
