import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/lifecycle/analysis_outside_app_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/editor/application/active_editor_playback.dart';
import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_memory_pause_provider.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_analysis_detail_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 상태를 누르면 단계·시간·취소를 펼치고 실패 시 바로 표시
/// 선택한 타격 순간은 타구 줄에만 표시해 중복 안내 방지
class EditorAnalysisIndicator extends ConsumerStatefulWidget {
  const EditorAnalysisIndicator({super.key});

  @override
  ConsumerState<EditorAnalysisIndicator> createState() =>
      _EditorAnalysisIndicatorState();
}

class _EditorAnalysisIndicatorState
    extends ConsumerState<EditorAnalysisIndicator> {
  bool _isExpanded = false;

  static bool _isVisibleStatus(AutoTrackStatus status) =>
      status == AutoTrackStatus.analyzing || status == AutoTrackStatus.failed;

  static bool _isVisible(AutoTrackState state) =>
      _isVisibleStatus(state.status) && !state.isAnalyzingPickedImpact;

  void _onPillPressed() {
    BsHaptics.light();
    setState(() => _isExpanded = !_isExpanded);
  }

  /// 분석 취소: 화면 안 분석과 화면 밖 분석 모두
  void _onCancelPressed() {
    BsHaptics.light();
    ref.read(autoTrackProvider.notifier).cancel();
    ref.read(editorSessionProvider).analysisLink?.cancelAnalysis();
  }

  /// 다시 분석: 샷은 다시 찾기 확인 > 화면 밖 분석 연결이 있으면 대기열 맨 앞, 없으면 편집기 안에서
  Future<void> _onReanalyzePressed() async {
    BsHaptics.light();
    final String? shotId = ref.read(editorSessionProvider).shotId;
    if (shotId != null && !await confirmRefind(context, ref, shotId)) return;
    if (!mounted) return;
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

  @override
  Widget build(BuildContext context) {
    ref.listen<AutoTrackStatus>(
      autoTrackProvider.select((AutoTrackState state) => state.status),
      (AutoTrackStatus? previous, AutoTrackStatus next) {
        // 실패는 사유·버튼을 바로 보이게 펼침, 표시가 사라지면 다음을 위해 접음
        if (next == AutoTrackStatus.failed) setState(() => _isExpanded = true);
        if (!_isVisibleStatus(next)) setState(() => _isExpanded = false);
      },
    );
    final AutoTrackState state = ref.watch(autoTrackProvider);
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: _isVisible(state)
          ? _buildIndicator(state)
          : const SizedBox.shrink(),
    );
  }

  /// 지금 영상에 대한 이 기기 기록 중 가장 오래 걸린 시간 (기록이 없으면 null)
  Duration? _longestRecorded() {
    final Duration? videoDuration = ref
        .read(activeEditorPlaybackProvider)
        .current
        ?.videoDuration;
    if (videoDuration == null) return null;
    final String methodKey = ref
        .watch(analysisMethodSettingsProvider)
        .resultKey;
    return AnalysisDurationEstimator.longestRecorded(
      videoDurationSeconds:
          videoDuration.inMilliseconds / Duration.millisecondsPerSecond,
      recordedSecondsPerVideoSecond:
          ref.watch(analysisSpeedRecordProvider)[methodKey] ?? const <double>[],
    );
  }

  Widget _buildIndicator(AutoTrackState state) {
    // 분석 중인데 메모리를 기다리는 동안만 (대기·실패는 제외)
    final bool isPaused =
        state.status == AutoTrackStatus.analyzing &&
        state.waitingAheadCount == null &&
        ref.watch(isAnalysisPausedForMemoryProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BsSpacing.screenEdge,
        BsSpacing.xs,
        BsSpacing.screenEdge,
        BsSpacing.xs,
      ),
      child: BsPanel(
        style: BsSurfaceStyle.raised,
        radius: BsRadius.inner,
        child: _buildResizing(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _buildPill(state, isPaused: isPaused),
              // 펼치면 단계 줄이 진행을 보여 줘 접힌 상태에서만
              if (state.status == AutoTrackStatus.analyzing && !_isExpanded)
                _buildProgressBar(state.progress.fraction),
              if (_isExpanded)
                Padding(
                  padding: const EdgeInsets.only(
                    left: BsSpacing.lg,
                    right: BsSpacing.lg,
                    bottom: BsSpacing.sm,
                  ),
                  child: EditorAnalysisDetailPanel(
                    state: state,
                    isPaused: isPaused,
                    isDeviceHot: ref.watch(isAnalysisDeviceHotProvider),
                    longestRecorded: _longestRecorded(),
                    onCancelPressed: _onCancelPressed,
                    onReanalyzePressed: _onReanalyzePressed,
                    onDismissFailurePressed: ref
                        .read(autoTrackProvider.notifier)
                        .dismissFailure,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 진행 막대 (알약 아래, 좌우는 글과 같은 여백)
  Widget _buildProgressBar(double fraction) {
    return Padding(
      padding: const EdgeInsets.only(
        left: BsSpacing.md,
        right: BsSpacing.md,
        bottom: BsSpacing.sm,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BsRadius.pill),
        child: LinearProgressIndicator(
          value: fraction,
          minHeight: BsSpacing.xs,
          color: BsColors.filmRange,
          backgroundColor: BsColors.separatorLine,
        ),
      ),
    );
  }

  /// 펼침·접힘 크기 변화 애니메이션
  Widget _buildResizing(Widget child) =>
      BsAnimatedSize(alignment: Alignment.topLeft, child: child);

  /// 접힌 알약 한 줄: 상태 표시 > 문구 > 펼침 화살표 (줄 전체가 버튼, 높이 touchTarget)
  Widget _buildPill(AutoTrackState state, {required bool isPaused}) {
    // 샷에 이어진 분석이어도 이 기기가 앱 밖에서 계속하지 못하면 앱을 켜 두라고 안내 (#1076)
    final bool isContinuedAfterClose =
        ref.watch(
          editorSessionProvider.select(
            (EditorSession session) => session.analysisLink != null,
          ),
        ) &&
        ref.watch(isAnalysisContinuedOutsideAppProvider);
    final AppLocalizations texts = AppLocalizations.of(context);
    final String label = isPaused
        ? AutoTrackStatusLabels.formatPausedProgress(texts, state.progress)
        : _toPillLabel(
            texts,
            state,
            isContinuedAfterClose: isContinuedAfterClose,
          );
    return BsPressable(
      semanticLabel: label,
      semanticValue: _isExpanded ? texts.editorExpanded : texts.editorCollapsed,
      onPressed: _onPillPressed,
      child: ConstrainedBox(
        // 여러 줄 문구는 높이를 늘림
        constraints: const BoxConstraints(minHeight: BsSizes.touchTarget),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            BsSpacing.md,
            BsSpacing.xxs,
            BsSpacing.sm,
            BsSpacing.xxs,
          ),
          child: Row(
            children: <Widget>[
              _buildStatusMark(state, isPaused: isPaused),
              const SizedBox(width: BsSpacing.sm),
              Expanded(
                child: Text(
                  KoreanLineBreak.keepWordsWhole(label),
                  semanticsLabel: label,
                  style: BsTypography.label.copyWith(
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: BsSpacing.xs),
              AnimatedRotation(
                turns: _isExpanded ? 0.5 : 0,
                duration: BsMotion.resolve(context, BsMotion.fast),
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: BsSizes.iconSmall,
                  color: BsColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 상태 표시: 분석 중 = 진행 궤적, 멈춤 = 일시정지, 대기 = 시계, 실패 = 경고
  Widget _buildStatusMark(AutoTrackState state, {required bool isPaused}) {
    if (isPaused) {
      return const Icon(
        Icons.pause_circle_outline_rounded,
        size: BsSizes.iconSmall,
        color: BsColors.textSecondary,
      );
    }
    if (state.status == AutoTrackStatus.failed) {
      return const Icon(
        Icons.error_outline_rounded,
        size: BsSizes.iconSmall,
        color: BsColors.danger,
      );
    }
    if (state.waitingAheadCount != null) {
      return const Icon(
        Icons.schedule_rounded,
        size: BsSizes.iconSmall,
        color: BsColors.textSecondary,
      );
    }
    return AnalysisTrajectoryMark(fraction: state.progress.fraction);
  }

  /// 실패는 그대로, 초안 타구가 있으면 찾은 수, 그 외 대기·분석 중은 닫기 동작을 붙임
  static String _toPillLabel(
    AppLocalizations texts,
    AutoTrackState state, {
    required bool isContinuedAfterClose,
  }) {
    if (state.status == AutoTrackStatus.failed) {
      return AutoTrackStatusLabels.toFailedPillLabel(texts);
    }
    if (state.draftShots.isNotEmpty && state.waitingAheadCount == null) {
      return AutoTrackStatusLabels.formatDraftPill(
        texts,
        state.draftShots.length,
        state.progress,
      );
    }
    return AutoTrackStatusLabels.withCloseBehavior(
      texts,
      state.waitingAheadCount != null
          ? AutoTrackStatusLabels.toWaitingPillLabel(texts)
          : AutoTrackStatusLabels.formatAnalyzingPill(texts, state.progress),
      isContinuedAfterClose: isContinuedAfterClose,
    );
  }
}
