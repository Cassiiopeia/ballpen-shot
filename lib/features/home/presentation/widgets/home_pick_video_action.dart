import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/features/analysis_limit/application/remaining_analysis_provider.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/daily_limit_sheet.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/recently_deleted_shortcut.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_state.dart';
import 'package:ballpen_shot/features/video_import/presentation/video_import_labels.dart';

import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상 고르기 주 버튼 자리: 열기·저장 실패 한 줄 또는 가져오기 안내(공간 부족·끊김) + 버튼 (여는 중에는 진행 표시, 가져오는 중에는 비활성)
class HomePickVideoAction extends ConsumerWidget {
  const HomePickVideoAction({
    super.key,
    required this.isOpeningVideo,
    required this.hasOpenFailed,
    this.hasSaveFailed = false,
    this.skippedVideoCount = 0,
    required this.onPressed,
    this.isFloating = false,
  });

  final bool isOpeningVideo;
  final bool hasOpenFailed;
  // 영상 1개를 보관함에 저장하지 못해 가져오기를 멈춤
  final bool hasSaveFailed;
  // 고른 영상 중 복사하지 못해 건너뛴 수 (0이면 안 보임)
  final int skippedVideoCount;
  final VoidCallback onPressed;

  // 격자 위에 떠 있는 자리: 오류 글이 묻히지 않게 단색 패널에 담음
  final bool isFloating;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VideoImportState importState = ref.watch(videoImportProvider);
    final AppLocalizations texts = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _buildOpenFailedMessage(texts, importState),
        // 공간 부족이면 지운 샷을 비우러 가는 길
        if (importState.phase == VideoImportPhase.stoppedForLowSpace)
          const RecentlyDeletedShortcut(
            padding: EdgeInsets.only(bottom: BsSpacing.floatingStackGap),
          ),
        _RemainingAnalysisLine(isFloating: isFloating),
        _buildPickVideoButton(texts, isImportRunning: importState.isRunning),
      ],
    );
  }

  /// 가져오기 안내 (공간 부족은 고장이 아니라 일반 글 색, 줄 바꿈은 문장 단위로 고정)
  Widget? _buildImportNotice(
    AppLocalizations texts,
    VideoImportState importState,
  ) {
    final (String title, String? body)? lines = switch (importState.phase) {
      VideoImportPhase.stoppedForLowSpace => (
        VideoImportLabels.toLowSpaceTitle(texts),
        VideoImportLabels.formatLowSpaceBody(texts, importState.importedCount),
      ),
      VideoImportPhase.stoppedForSaveFailure => (
        VideoImportLabels.toSaveFailureTitle(texts),
        VideoImportLabels.formatSaveFailureBody(
          texts,
          importState.importedCount,
        ),
      ),
      VideoImportPhase.interrupted => (
        VideoImportLabels.formatInterrupted(
          texts,
          importState.notImportedCount,
        ),
        null,
      ),
      _ => null,
    };
    if (lines == null) return null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(lines.$1, textAlign: TextAlign.center, style: BsTypography.label),
        if (lines.$2 != null)
          Text(
            lines.$2!,
            textAlign: TextAlign.center,
            style: BsTypography.label.copyWith(
              color: BsColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
      ],
    );
  }

  /// 한 줄 안내: 가져오기 안내 > 열기 실패 > 저장 실패 > 건너뛴 영상 수 (모두 아니면 안 보임)
  Widget _buildOpenFailedMessage(
    AppLocalizations texts,
    VideoImportState importState,
  ) {
    final Widget? importNotice = _buildImportNotice(texts, importState);
    final bool hasMessage =
        importNotice != null ||
        hasOpenFailed ||
        hasSaveFailed ||
        skippedVideoCount > 0;
    final Widget message =
        importNotice ??
        Text(
          hasOpenFailed
              ? texts.homeOpenFailed
              : hasSaveFailed
              ? texts.homeImportSaveFailedTitle
              : texts.homeSkippedVideos(skippedVideoCount),
          textAlign: TextAlign.center,
          style: BsTypography.label.copyWith(color: BsColors.danger),
        );
    return BsAnimatedSize(
      child: hasMessage
          ? Padding(
              padding: const EdgeInsets.only(
                bottom: BsSpacing.floatingStackGap,
              ),
              child: isFloating
                  ? BsPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BsSpacing.lg,
                        vertical: BsSpacing.md,
                      ),
                      child: message,
                    )
                  : message,
            )
          : const SizedBox(width: double.infinity),
    );
  }

  /// 주 버튼 자리: 열기 중에는 진행 표시로 교체
  Widget _buildPickVideoButton(
    AppLocalizations texts, {
    required bool isImportRunning,
  }) {
    return SizedBox(
      height: BsSizes.floatingBarHeight,
      child: AnimatedSwitcher(
        duration: BsMotion.fast,
        child: isOpeningVideo
            ? Row(
                key: const ValueKey<String>('openingVideo'),
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  const TrajectoryLoading(isCompact: true),
                  const SizedBox(width: BsSpacing.sm),
                  Flexible(
                    child: Text(
                      texts.homeOpeningVideo,
                      style: BsTypography.label,
                    ),
                  ),
                ],
              )
            // 흐린 버튼 뒤로 격자가 비치지 않게 바탕을 깐 뒤 흐림
            : DecoratedBox(
                decoration: const BoxDecoration(
                  color: BsColors.background,
                  borderRadius: BorderRadius.all(
                    Radius.circular(BsRadius.pill),
                  ),
                ),
                child: IgnorePointer(
                  ignoring: isImportRunning,
                  child: AnimatedOpacity(
                    opacity: isImportRunning
                        ? BsMotion.disabledControlOpacity
                        : 1,
                    duration: BsMotion.fast,
                    child: BsPillButton(
                      label: texts.commonPickVideo,
                      icon: Icons.video_library_rounded,
                      isPrimary: true,
                      isExpanded: true,
                      onPressed: onPressed,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// 무료의 남은 분석 수 한 줄: "오늘 2개 남음", 다 쓰면 다시 열리는 때 (제한 없으면 안 보임)
class _RemainingAnalysisLine extends ConsumerWidget {
  const _RemainingAnalysisLine({required this.isFloating});

  final bool isFloating;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int? remaining = ref.watch(remainingAnalysisCountProvider);
    if (remaining == null) return const SizedBox.shrink();
    final DateTime now = ref.watch(currentTimeProvider)();
    final String line = remaining > 0
        ? AppLocalizations.of(context).limitRemainingToday(remaining)
        : DailyLimitSheet.formatResetLine(
            AppLocalizations.of(context),
            ref.watch(dailyAnalysisCountProvider).rolledTo(now).resetAt,
            now,
          );
    final Widget text = Text(
      line,
      textAlign: TextAlign.center,
      style: BsTypography.label.copyWith(color: BsColors.textSecondary),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: BsSpacing.floatingStackGap),
      // 격자 위에 뜬 자리에서는 글이 묻히지 않게 판에 담음
      // 높이를 토큰에 맞춤: 삭제 알림 위치 계산과 같은 값
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: BsSizes.floatingCountPillHeight,
        ),
        child: isFloating
            ? BsPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: BsSpacing.lg,
                  vertical: BsSpacing.sm,
                ),
                child: Center(widthFactor: 1, heightFactor: 1, child: text),
              )
            : Center(heightFactor: 1, child: text),
      ),
    );
  }
}
