import 'dart:async';

import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_step_progress.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 표시를 펼친 내용 (진행률은 위 알약): 분석 중 = 단계 막대 + 지금 하는 일 + 시간·남은 영상 + 분석 취소
/// 대기 = 순번 + 분석 취소, 실패 = 사유 + 다시 분석·닫기
class EditorAnalysisDetailPanel extends StatelessWidget {
  const EditorAnalysisDetailPanel({
    super.key,
    required this.state,
    required this.onCancelPressed,
    required this.onReanalyzePressed,
    required this.onDismissFailurePressed,
  });

  final AutoTrackState state;
  final VoidCallback onCancelPressed;
  final VoidCallback onReanalyzePressed;
  final VoidCallback onDismissFailurePressed;

  @override
  Widget build(BuildContext context) {
    final int? waitingAheadCount = state.waitingAheadCount;
    return switch (state.status) {
      AutoTrackStatus.failed => _buildFailed(),
      _ when waitingAheadCount != null => _buildWaiting(waitingAheadCount),
      _ => _buildAnalyzing(),
    };
  }

  Widget _buildAnalyzing() {
    final AnalysisProgress progress = state.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const SizedBox(height: BsSpacing.xs),
        BsStepProgress(
          stepLabels: AutoTrackStatusLabels.stepShortLabels,
          currentStepIndex: AutoTrackStatusLabels.toStepIndex(progress.stage),
        ),
        const SizedBox(height: BsSpacing.md),
        Text(
          AutoTrackStatusLabels.toActivityLine(progress.stage),
          style: BsTypography.label,
        ),
        const SizedBox(height: BsSpacing.xs),
        _AnalysisTimeLine(
          progress: progress,
          remainingJobCount: state.remainingJobCount,
        ),
        _buildActionRow(<Widget>[_buildCancelButton()]),
      ],
    );
  }

  Widget _buildWaiting(int waitingAheadCount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          AutoTrackStatusLabels.formatWaitingAhead(waitingAheadCount),
          style: BsTypography.sectionTitle,
        ),
        _buildActionRow(<Widget>[_buildCancelButton()]),
      ],
    );
  }

  Widget _buildFailed() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          AutoTrackStatusLabels.toFailureLine(state.failureReason),
          style: BsTypography.sectionTitle,
        ),
        _buildActionRow(<Widget>[
          BsPillButton(
            label: BsLabels.close,
            isTextOnly: true,
            isCompact: true,
            onPressed: onDismissFailurePressed,
          ),
          const SizedBox(width: BsSpacing.sm),
          BsPillButton(
            label: BsLabels.reanalyze,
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

  Widget _buildCancelButton() {
    return BsPillButton(
      label: BsLabels.cancelAnalysis,
      isTextOnly: true,
      isCompact: true,
      onPressed: onCancelPressed,
    );
  }
}

/// 시간 한 줄: 남은 시간 신호가 있으면 "약 3분 남음", 없으면 "1분 12초 지남" (1초마다 갱신) + 남은 영상 수
class _AnalysisTimeLine extends StatefulWidget {
  const _AnalysisTimeLine({
    required this.progress,
    required this.remainingJobCount,
  });

  final AnalysisProgress progress;
  final int remainingJobCount;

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
    final List<String> parts = <String>[
      if (remaining != null)
        AutoTrackStatusLabels.formatEstimatedRemaining(remaining)
      else if (elapsed != null)
        AutoTrackStatusLabels.formatElapsed(elapsed),
      if (widget.remainingJobCount > 0)
        AutoTrackStatusLabels.formatRemaining(widget.remainingJobCount),
    ];
    return Text(
      parts.join(' · '),
      style: BsTypography.label.copyWith(
        color: BsColors.textSecondary,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
  }
}
