import 'dart:async';

import 'package:flutter/material.dart';

import 'package:ballpen_shot/core/format/analysis_resume_hint.dart';
import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_step_progress.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 표시를 펼친 내용 (진행률은 위 알약): 분석 중 = 단계 막대 + 지금 하는 일 + 시간·남은 영상 + 분석 취소
/// 대기 = 순번 + 분석 취소, 실패 = 사유 + 다시 분석·닫기
class EditorAnalysisDetailPanel extends StatelessWidget {
  const EditorAnalysisDetailPanel({
    super.key,
    required this.state,
    this.isPaused = false,
    required this.onCancelPressed,
    required this.onReanalyzePressed,
    required this.onDismissFailurePressed,
  });

  final AutoTrackState state;
  // 메모리를 기다리며 멈춘 동안: 멈춤 안내로 바꾸고 시간 줄은 갱신하지 않음
  final bool isPaused;
  final VoidCallback onCancelPressed;
  final VoidCallback onReanalyzePressed;
  final VoidCallback onDismissFailurePressed;

  @override
  Widget build(BuildContext context) {
    final int? waitingAheadCount = state.waitingAheadCount;
    final AppLocalizations texts = AppLocalizations.of(context);
    return switch (state.status) {
      AutoTrackStatus.failed => _buildFailed(texts),
      _ when waitingAheadCount != null => _buildWaiting(texts),
      _ => _buildAnalyzing(texts),
    };
  }

  Widget _buildAnalyzing(AppLocalizations texts) {
    final AnalysisProgress progress = state.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SizedBox(height: BsSpacing.xs),
        BsStepProgress(
          stepLabels: AutoTrackStatusLabels.toStepShortLabels(texts),
          currentStepIndex: AutoTrackStatusLabels.toStepIndex(progress.stage),
          isPaused: isPaused,
        ),
        const SizedBox(height: BsSpacing.md),
        Text(
          isPaused
              ? KoreanLineBreak.keepWordsWhole(
                  AutoTrackStatusLabels.toPausedForMemoryLine(texts),
                )
              : AutoTrackStatusLabels.toActivityLine(texts, progress.stage),
          style: BsTypography.label,
        ),
        Row(
          children: <Widget>[
            Expanded(
              child: isPaused
                  ? Text(
                      KoreanLineBreak.keepWordsWhole(
                        AnalysisResumeHint.toLine(texts),
                      ),
                      style: BsTypography.label.copyWith(
                        color: BsColors.textSecondary,
                      ),
                    )
                  : _AnalysisTimeLine(progress: progress),
            ),
            _buildCancelButton(texts),
          ],
        ),
      ],
    );
  }

  Widget _buildWaiting(AppLocalizations texts) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            AutoTrackStatusLabels.toWaitingTitle(texts),
            style: BsTypography.sectionTitle,
          ),
        ),
        _buildCancelButton(texts),
      ],
    );
  }

  Widget _buildFailed(AppLocalizations texts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          AutoTrackStatusLabels.toFailureLine(texts, state.failureReason),
          style: BsTypography.sectionTitle,
        ),
        _buildActionRow(<Widget>[
          BsPillButton(
            label: texts.commonClose,
            isTextOnly: true,
            isCompact: true,
            onPressed: onDismissFailurePressed,
          ),
          const SizedBox(width: BsSpacing.sm),
          BsPillButton(
            label: texts.commonReanalyze,
            icon: Icons.refresh_rounded,
            isPrimary: true,
            isCompact: true,
            onPressed: onReanalyzePressed,
          ),
        ]),
      ],
    );
  }

  /// 오른쪽 아래 버튼 줄 (위 내용과 간격)
  Widget _buildActionRow(List<Widget> buttons) {
    return Padding(
      padding: const EdgeInsets.only(top: BsSpacing.sm),
      child: Row(mainAxisAlignment: MainAxisAlignment.end, children: buttons),
    );
  }

  Widget _buildCancelButton(AppLocalizations texts) {
    return BsPillButton(
      label: texts.commonCancelAnalysis,
      isTextOnly: true,
      isCompact: true,
      onPressed: onCancelPressed,
    );
  }
}

/// 시간 한 줄: 남은 시간 신호가 있으면 "약 3분 남음", 없으면 "1분 12초 지남" (1초마다 갱신)
class _AnalysisTimeLine extends StatefulWidget {
  const _AnalysisTimeLine({required this.progress});

  final AnalysisProgress progress;

  @override
  State<_AnalysisTimeLine> createState() => _AnalysisTimeLineState();
}

class _AnalysisTimeLineState extends State<_AnalysisTimeLine> {
  // 경과 시간 갱신 간격
  static const Duration _tickInterval = Duration(seconds: 1);

  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(_tickInterval, (_) => setState(() {}));
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Duration? remaining = widget.progress.estimatedRemaining;
    final Duration? elapsed = widget.progress.elapsedAt(DateTime.now());
    final AppLocalizations texts = AppLocalizations.of(context);
    final String timeLine = remaining != null
        ? AutoTrackStatusLabels.formatEstimatedRemaining(texts, remaining)
        : elapsed != null
        ? AutoTrackStatusLabels.formatElapsed(texts, elapsed)
        : '';
    return Text(
      timeLine,
      style: BsTypography.label.copyWith(
        color: BsColors.textSecondary,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
  }
}
