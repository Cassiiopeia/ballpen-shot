import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_memory_pause_provider.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/analysis_status_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_linear_progress.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_state.dart';
import 'package:ballpen_shot/features/video_import/presentation/video_import_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 줄: 영상 고르기 위에 떠 있는 한 줄 "분석 중 2/5 · 공 찾는 중 · 57%" + 얇은 진행 막대, 누르면 목록 시트
/// 가져오는 동안은 같은 자리에서 "가져오는 중 3/12" + 취소 (끝나면 분석 줄로 이어짐)
/// 볼 것이 없으면(AnalysisQueueSummary.isVisible) 높이 0, 보일 때는 아래에 쌓기 간격 포함
class AnalysisQueueBar extends ConsumerWidget {
  const AnalysisQueueBar({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AnalysisQueueSummary summary = ref.watch(
      analysisQueueProvider.select(AnalysisQueueSummary.fromJobs),
    );
    // 분석이 메모리를 기다리는 동안은 단계 대신 "잠시 멈춤"
    final bool isPaused =
        summary.hasActiveJob && ref.watch(isAnalysisPausedForMemoryProvider);
    final VideoImportState importState = ref.watch(videoImportProvider);
    final bool isImportShown = importState.isShownInBar;
    final AppLocalizations texts = AppLocalizations.of(context);
    return BsAnimatedSize(
      alignment: Alignment.bottomCenter,
      child: isImportShown || summary.isVisible
          ? Padding(
              padding: const EdgeInsets.only(
                bottom: BsSpacing.floatingStackGap,
              ),
              // 가져오기 줄 <-> 분석 줄은 서로 흐려지며 바뀜 (순간 사라지지 않게)
              child: AnimatedSwitcher(
                duration: BsMotion.resolve(context, BsMotion.normal),
                child: KeyedSubtree(
                  key: ValueKey<bool>(isImportShown),
                  child: isImportShown
                      ? _buildImportBar(ref, texts, importState)
                      : _buildBar(texts, summary, isPaused: isPaused),
                ),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  /// 가져오는 줄: 개수를 알면 끝낸 수 / 전체 + 진행 막대, 모르면 잔잔한 대기 막대, 취소는 줄 안 칩
  Widget _buildImportBar(
    WidgetRef ref,
    AppLocalizations texts,
    VideoImportState importState,
  ) {
    final String title = switch (importState.phase) {
      VideoImportPhase.importing ||
      VideoImportPhase.completed => VideoImportLabels.formatImporting(
        texts,
        importState.importedCount,
        importState.totalCount,
      ),
      VideoImportPhase.cancelled => VideoImportLabels.formatCancelled(
        texts,
        importState.importedCount,
      ),
      _ => VideoImportLabels.toPreparing(texts),
    };
    return _buildPill(
      semanticLabel: title,
      title: title,
      detail: '',
      progress: importState.progressFraction,
      isProgressWaiting: importState.isCountUnknown,
      hasProgressBar: importState.hasProgressBar,
      trailing: importState.isRunning
          ? BsPillButton(
              label: texts.commonCancel,
              // 알약 바탕(보조 버튼 색)과 같은 색이면 묻혀서 흰 칩
              isPrimary: true,
              isCompact: true,
              isDense: true,
              onPressed: () =>
                  ref.read(videoImportProvider.notifier).requestCancel(),
            )
          : null,
    );
  }

  Widget _buildBar(
    AppLocalizations texts,
    AnalysisQueueSummary summary, {
    required bool isPaused,
  }) {
    final String title = AnalysisStatusLabels.formatBarTitle(
      texts,
      summary,
      isPaused: isPaused,
    );
    final String detail = AnalysisStatusLabels.formatBarDetail(
      texts,
      summary,
      isPaused: isPaused,
    );
    return _buildPill(
      semanticLabel: '$title $detail',
      title: title,
      detail: detail,
      progress: summary.hasActiveJob ? summary.overallFraction : 1,
      isDanger: !summary.hasActiveJob && summary.failedCount > 0,
      onPressed: () {
        BsHaptics.light();
        onPressed();
      },
      trailing: const Icon(
        Icons.keyboard_arrow_up_rounded,
        size: BsSizes.icon,
        color: BsColors.textSecondary,
      ),
    );
  }

  /// 떠 있는 알약 한 줄: 제목 · 상태 + 진행 막대 + 오른쪽 끝 요소 (누를 일이 없으면 onPressed null)
  Widget _buildPill({
    required String semanticLabel,
    required String title,
    required String detail,
    required double? progress,
    bool isProgressWaiting = false,
    bool hasProgressBar = true,
    bool isDanger = false,
    VoidCallback? onPressed,
    Widget? trailing,
  }) {
    final Widget pill = BsPanel(
      style: BsSurfaceStyle.floatingBar,
      radius: BsRadius.pill,
      child: SizedBox(
        width: double.infinity,
        height: BsSizes.floatingStatusBarHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xl),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  // 진행 막대는 문구 줄 전체 폭
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _buildTexts(title, detail),
                    if (hasProgressBar) ...<Widget>[
                      const SizedBox(height: BsSpacing.sm),
                      // 진행 중: 묶음 전체 진행률(영상이 바뀌어도 앞으로만), 끝남: 가득(실패가 있으면 위험 색)
                      BsLinearProgress(
                        progress: progress,
                        isDanger: isDanger,
                        isWaiting: isProgressWaiting,
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: BsSpacing.md),
                trailing,
              ],
            ],
          ),
        ),
      ),
    );
    return onPressed == null
        ? pill
        : BsPressable(
            semanticLabel: semanticLabel,
            onPressed: onPressed,
            child: pill,
          );
  }

  Widget _buildTexts(String title, String detail) {
    // 긴 언어·큰 글자: 말줄임 대신 한 줄 전체를 폭에 맞게 줄임
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        children: <Widget>[
          Text(
            title,
            maxLines: 1,
            style: BsTypography.label.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          Text(
            // 상태 글이 없으면(끝남, 실패 없음) 구분도 없음
            detail.isEmpty
                ? detail
                : '${AnalysisStatusLabels.barSegmentSeparator}$detail',
            maxLines: 1,
            style: BsTypography.label.copyWith(
              color: BsColors.textSecondary,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
