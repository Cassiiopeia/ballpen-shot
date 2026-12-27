import 'dart:async';

import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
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
    this.isDeviceHot = false,
    this.longestRecorded,
    required this.onCancelPressed,
    required this.onReanalyzePressed,
    required this.onDismissFailurePressed,
  });

  final AutoTrackState state;
  // 메모리를 기다리며 멈춘 동안: 멈춤 안내로 바꾸고 시간 줄은 갱신하지 않음
  final bool isPaused;
  // 휴대폰이 뜨거움, 이 기기 기록 중 가장 오래 걸린 시간 (없으면 null): 시간 줄 뒤 안내
  final bool isDeviceHot;
  final Duration? longestRecorded;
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
        ...isPaused
            ? _buildPausedLines(texts)
            : _buildProgressLines(texts, progress),
      ],
    );
  }

  /// 멈춤: 안내 > 이어 하기 안내 + 분석 취소
  List<Widget> _buildPausedLines(AppLocalizations texts) => <Widget>[
    Text(
      KoreanLineBreak.keepWordsWhole(
        AutoTrackStatusLabels.toPausedForMemoryLine(texts),
      ),
      style: BsTypography.label,
    ),
    Row(
      children: <Widget>[
        Expanded(
          child: Text(
            KoreanLineBreak.keepWordsWhole(AnalysisResumeHint.toLine(texts)),
            style: BsTypography.label.copyWith(color: BsColors.textSecondary),
          ),
        ),
        _buildCancelButton(texts),
      ],
    ),
  ];

  /// 분석 중: 지금 하는 일 + 분석 취소 > 시간 줄 (안내가 붙어도 한 줄이게 전체 폭)
  List<Widget> _buildProgressLines(
    AppLocalizations texts,
    AnalysisProgress progress,
  ) => <Widget>[
    Row(
      children: <Widget>[
        Expanded(
          child: Text(
            AutoTrackStatusLabels.toActivityLine(texts, progress.stage),
            style: BsTypography.label,
          ),
        ),
        _buildCancelButton(texts),
      ],
    ),
    _AnalysisTimeLine(
      progress: progress,
      isDeviceHot: isDeviceHot,
      longestRecorded: longestRecorded,
    ),
  ];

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
/// 뒤에 안내 하나: 뜨거우면 발열, 아니면 평소보다 오래 걸림 (한 번 나오면 그 분석 동안 유지)
class _AnalysisTimeLine extends StatefulWidget {
  const _AnalysisTimeLine({
    required this.progress,
    required this.isDeviceHot,
    required this.longestRecorded,
  });

  final AnalysisProgress progress;
  final bool isDeviceHot;
  final Duration? longestRecorded;

  @override
  State<_AnalysisTimeLine> createState() => _AnalysisTimeLineState();
}

class _AnalysisTimeLineState extends State<_AnalysisTimeLine> {
  // 경과 시간 갱신 간격
  static const Duration _tickInterval = Duration(seconds: 1);
  // 자리 계산용 가장 긴 남은 시간 (두 줄이 될 화면은 처음부터 두 줄 자리)
  static const Duration _widestRemaining = Duration(minutes: 59, seconds: 59);

  late final Timer _ticker;
  bool _hasShownHot = false;
  bool _hasShownSlow = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(_tickInterval, (_) => setState(() {}));
  }

  @override
  void didUpdateWidget(_AnalysisTimeLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 다른 분석
    if (oldWidget.progress.startedAt != widget.progress.startedAt) {
      _hasShownHot = false;
      _hasShownSlow = false;
    }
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
    final Duration? longest = widget.longestRecorded;
    _hasShownHot |= widget.isDeviceHot;
    _hasShownSlow |=
        longest != null &&
        elapsed != null &&
        AnalysisDurationEstimator.isSlowerThanUsual(
          elapsed: elapsed,
          longest: longest,
        );
    final String? note = _hasShownHot
        ? texts.analysisStatusHotDevice
        : _hasShownSlow
        ? texts.analysisStatusSlowerThanUsual
        : null;
    final String widestNote =
        texts.analysisStatusHotDevice.length >
            texts.analysisStatusSlowerThanUsual.length
        ? texts.analysisStatusHotDevice
        : texts.analysisStatusSlowerThanUsual;
    return Stack(
      children: <Widget>[
        // 안내가 붙어도 카드 높이가 바뀌지 않게 가장 긴 줄의 자리
        Visibility(
          visible: false,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: _buildLine(
            AutoTrackStatusLabels.withTimeNote(
              AutoTrackStatusLabels.formatEstimatedRemaining(
                texts,
                _widestRemaining,
              ),
              widestNote,
            ),
          ),
        ),
        _buildLine(AutoTrackStatusLabels.withTimeNote(timeLine, note)),
      ],
    );
  }

  Widget _buildLine(String line) => Text(
    KoreanLineBreak.keepWordsWhole(line),
    semanticsLabel: line,
    style: BsTypography.label.copyWith(
      color: BsColors.textSecondary,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    ),
  );
}
