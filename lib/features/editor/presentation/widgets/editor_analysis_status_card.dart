import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_step_progress.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 편집 화면 분석 상태 카드 (영상 전체를 덮지 않는 작은 반투명 카드)
/// 분석 중 = 단계 이름 + 단계 막대 3칸 + 남은 영상 수 + 분석 취소, 대기 = 앞에 남은 수 + 분석 취소, 실패 = 사유 한 줄 + 다시 분석·닫기
/// 그 밖의 상태에서는 아무것도 없음 (끝나면 사라지며 결과 알림으로 넘어감)
/// 버튼 밖 글자·막대는 누름을 통과시켜 분석 중에도 영상에 점을 찍을 수 있음
class EditorAnalysisStatusCard extends ConsumerWidget {
  const EditorAnalysisStatusCard({super.key});

  static const String reanalyzeLabel = '다시 분석';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AutoTrackState state = ref.watch(autoTrackProvider);
    final int? waitingAheadCount = state.waitingAheadCount;
    final Widget? content = switch (state.status) {
      AutoTrackStatus.analyzing when waitingAheadCount != null => _buildWaiting(
        ref,
        waitingAheadCount,
      ),
      AutoTrackStatus.analyzing => _buildAnalyzing(ref, state),
      AutoTrackStatus.failed => _buildFailed(ref, state),
      _ => null,
    };
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: content == null
          ? const SizedBox.shrink()
          : KeyedSubtree(
              key: ValueKey<String>(_toCardKey(state)),
              child: _buildPanel(content),
            ),
    );
  }

  /// 대기 > 분석 중 > 실패가 바뀔 때만 카드를 바꿔 페이드 (단계 변화는 카드 안에서)
  static String _toCardKey(AutoTrackState state) =>
      state.status == AutoTrackStatus.analyzing &&
          state.waitingAheadCount != null
      ? 'waiting'
      : state.status.name;

  Widget _buildPanel(Widget content) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: BsSizes.analysisCardMaxWidth),
      child: BsPanel(
        style: BsSurfaceStyle.videoOverlay,
        radius: BsRadius.lg,
        padding: const EdgeInsets.fromLTRB(
          BsSpacing.lg,
          BsSpacing.md,
          BsSpacing.lg,
          BsSpacing.xs,
        ),
        child: AnimatedSize(
          duration: BsMotion.normal,
          curve: BsMotion.curve,
          child: content,
        ),
      ),
    );
  }

  Widget _buildAnalyzing(WidgetRef ref, AutoTrackState state) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IgnorePointer(
          child: Column(
            children: <Widget>[
              Text(
                AutoTrackStatusLabels.toStepTitle(state.stage),
                textAlign: TextAlign.center,
                style: BsTypography.headline,
              ),
              const SizedBox(height: BsSpacing.md),
              BsStepProgress(
                stepLabels: AutoTrackStatusLabels.stepShortLabels,
                currentStepIndex: AutoTrackStatusLabels.toStepIndex(
                  state.stage,
                ),
              ),
              if (state.remainingJobCount > 0) ...<Widget>[
                const SizedBox(height: BsSpacing.sm),
                Text(
                  AutoTrackStatusLabels.formatRemaining(
                    state.remainingJobCount,
                  ),
                  textAlign: TextAlign.center,
                  style: BsTypography.caption.copyWith(
                    color: BsColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        _buildCancelButton(ref),
      ],
    );
  }

  Widget _buildWaiting(WidgetRef ref, int waitingAheadCount) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IgnorePointer(
          child: Column(
            children: <Widget>[
              const Icon(
                Icons.schedule_rounded,
                size: BsSizes.icon,
                color: BsColors.textSecondary,
              ),
              const SizedBox(height: BsSpacing.sm),
              Text(
                AutoTrackStatusLabels.formatWaitingAhead(waitingAheadCount),
                textAlign: TextAlign.center,
                style: BsTypography.headline,
              ),
            ],
          ),
        ),
        _buildCancelButton(ref),
      ],
    );
  }

  Widget _buildFailed(WidgetRef ref, AutoTrackState state) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IgnorePointer(
          child: Column(
            children: <Widget>[
              const Icon(
                Icons.error_outline_rounded,
                size: BsSizes.icon,
                color: BsColors.danger,
              ),
              const SizedBox(height: BsSpacing.sm),
              Text(
                AutoTrackStatusLabels.toFailureLine(state.failureReason),
                textAlign: TextAlign.center,
                style: BsTypography.label,
              ),
            ],
          ),
        ),
        const SizedBox(height: BsSpacing.md),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            BsPillButton(
              label: reanalyzeLabel,
              icon: Icons.refresh_rounded,
              isPrimary: true,
              isCompact: true,
              onPressed: () => _onReanalyzePressed(ref),
            ),
            const SizedBox(width: BsSpacing.sm),
            BsPillButton(
              label: BsLabels.close,
              isTextOnly: true,
              isCompact: true,
              onPressed: ref.read(autoTrackProvider.notifier).dismissFailure,
            ),
          ],
        ),
        const SizedBox(height: BsSpacing.sm),
      ],
    );
  }

  Widget _buildCancelButton(WidgetRef ref) {
    return BsPillButton(
      label: BsLabels.cancelAnalysis,
      isTextOnly: true,
      isCompact: true,
      onPressed: () => _onCancelPressed(ref),
    );
  }

  /// 분석 취소: 화면 안 분석과 화면 밖 분석 모두
  void _onCancelPressed(WidgetRef ref) {
    BsHaptics.light();
    ref.read(autoTrackProvider.notifier).cancel();
    ref.read(editorSessionProvider).analysisLink?.cancelAnalysis();
  }

  /// 다시 분석: 화면 밖 분석 연결이 있으면 대기열 맨 앞, 없으면 편집기 안에서
  void _onReanalyzePressed(WidgetRef ref) {
    BsHaptics.light();
    final AutoTrackNotifier autoTrackNotifier = ref.read(
      autoTrackProvider.notifier,
    );
    final EditorAnalysisLink? analysisLink = ref
        .read(editorSessionProvider)
        .analysisLink;
    if (analysisLink == null) {
      autoTrackNotifier.restart();
      return;
    }
    autoTrackNotifier.dismissFailure();
    analysisLink.restartAnalysis();
  }
}
