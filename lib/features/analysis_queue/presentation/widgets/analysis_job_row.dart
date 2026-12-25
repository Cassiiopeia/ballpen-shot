import 'package:flutter/material.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/analysis_status_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 목록 한 줄: 그림 > 제목 + 상태 한 줄 > 동작 하나
/// 대기·분석 중 = 분석 취소, 실패 = [다시 분석](사유는 상태 줄), 끝남 = 열기 화살표
/// 줄 누름 = 편집 열기 (끝났거나 저장된 샷이 있는 줄)
class AnalysisJobRow extends StatelessWidget {
  const AnalysisJobRow({
    super.key,
    required this.job,
    required this.title,
    required this.leading,
    required this.waitingPosition,
    required this.onOpenPressed,
    required this.onRetryPressed,
    required this.onCancelPressed,
    this.isPaused = false,
  });

  // 이 글자 배율부터 글 버튼을 아래 줄로 (옆에 두면 이름·사유가 잘림)
  static const double _stackedTextScale = 1.3;

  /// 분석 카드·목록 줄의 글 버튼을 글 아래 줄에 둘지
  static bool isActionBelow(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) >= _stackedTextScale;

  final AnalysisJob job;
  final String title;
  // 샷 그림 (없으면 영상 아이콘), BsSizes.analysisRowThumbnail 한 변
  final Widget leading;
  // 대기 중일 때 순번 (1부터)
  final int waitingPosition;
  final VoidCallback onOpenPressed;
  final VoidCallback onRetryPressed;
  final VoidCallback onCancelPressed;
  // 메모리를 기다리며 멈춘 중 (분석 중인 줄이 "잠시 멈춤 · 45%"로 바뀜)
  final bool isPaused;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    // 샷이 있으면 분석 중·대기·실패도 편집 가능 (편집 화면이 분석을 이어 보여 줌)
    final bool canOpen =
        job.status == AnalysisJobStatus.finished || job.shotId != null;
    // 최소 높이만 고정: 큰 글자에서 줄바꿈한 실패 이유가 잘리지 않게 늘어남
    final Widget content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: BsSizes.queueRowHeight),
      child: Row(
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(BsRadius.sm),
            child: SizedBox.square(
              dimension: BsSizes.analysisRowThumbnail,
              child: leading,
            ),
          ),
          const SizedBox(width: BsSpacing.md),
          Expanded(child: _buildTexts(texts)),
          // 끝나기 전에도 열 수 있는 줄은 화살표로 표시 (끝난 줄은 오른쪽 동작 칸이 화살표)
          if (canOpen && job.status != AnalysisJobStatus.finished)
            const Icon(
              Icons.chevron_right_rounded,
              size: BsSizes.icon,
              color: BsColors.textSecondary,
            ),
        ],
      ),
    );
    final Widget openArea = canOpen
        ? BsPressable(
            semanticLabel: texts.queueEditSemantic(title),
            onPressed: onOpenPressed,
            child: content,
          )
        : content;
    // 글 버튼([다시 분석])만 아래 줄로, 아이콘 버튼은 그대로 옆
    if (job.status == AnalysisJobStatus.failed && isActionBelow(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[openArea, _buildAction(texts)],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: openArea),
        _buildAction(texts),
      ],
    );
  }

  Widget _buildTexts(AppLocalizations texts) {
    final String statusLine = AnalysisStatusLabels.formatJobStatus(
      texts,
      job,
      waitingPosition,
      isPaused: isPaused,
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BsTypography.label.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: BsSpacing.xxs),
        Text(
          // 큰 글자에서 낱말 중간에 끊지 않음
          KoreanLineBreak.keepWordsWhole(statusLine),
          semanticsLabel: statusLine,
          // 실패 이유·진행률은 큰 글자에서도 잘리지 않게 줄바꿈
          maxLines: job.status == AnalysisJobStatus.failed ? 3 : 2,
          overflow: TextOverflow.ellipsis,
          style: BsTypography.caption.copyWith(
            color: job.status == AnalysisJobStatus.failed
                ? BsColors.danger
                : BsColors.textSecondary,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  /// 오른쪽 동작: 상태마다 하나
  Widget _buildAction(AppLocalizations texts) {
    return switch (job.status) {
      AnalysisJobStatus.failed => BsPillButton(
        label: texts.commonReanalyze,
        icon: Icons.refresh_rounded,
        isCompact: true,
        isDense: true,
        onPressed: onRetryPressed,
      ),
      AnalysisJobStatus.finished => const SizedBox.square(
        dimension: BsSizes.touchTarget,
        child: Icon(
          Icons.chevron_right_rounded,
          size: BsSizes.icon,
          color: BsColors.textSecondary,
        ),
      ),
      AnalysisJobStatus.waiting ||
      AnalysisJobStatus.analyzing => _buildIconButton(
        icon: Icons.close_rounded,
        semanticLabel: texts.commonCancelAnalysis,
        onPressed: onCancelPressed,
      ),
    };
  }

  Widget _buildIconButton({
    required IconData icon,
    required String semanticLabel,
    required VoidCallback onPressed,
  }) {
    return BsPressable(
      semanticLabel: semanticLabel,
      onPressed: onPressed,
      child: SizedBox.square(
        dimension: BsSizes.touchTarget,
        child: Icon(
          icon,
          size: BsSizes.iconSmall,
          color: BsColors.textSecondary,
        ),
      ),
    );
  }
}
