import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_analysis_detail_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_activity_ring.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 편집 화면 분석 표시: 영상 아래 한 줄(도는 고리 + "분석 42% · 닫아도 계속돼요"), 누르면 펼쳐 단계·시간·취소
/// 닫기 동작 문구: 화면 밖 분석 연결이 있으면 계속, 없으면(편집 화면 안 분석) 멈춤
/// 초안 타구가 나온 뒤에는 찾은 타구 수와 진행 (#314)
/// 분석 중·대기·실패일 때만 보임 (실패는 펼친 채), 영상 밖 자리, 옵션 시트가 열린 동안은 실패 외 숨김 (영상 높이 확보)
/// 고른 타격 순간 분석은 타구 줄이 진행을 보여 줘 숨김 (#313)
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
    if (!_isExpanded) ref.read(editorProvider.notifier).closeOptionSheet();
    setState(() => _isExpanded = !_isExpanded);
  }

  /// 분석 취소: 화면 안 분석과 화면 밖 분석 모두
  void _onCancelPressed() {
    BsHaptics.light();
    ref.read(autoTrackProvider.notifier).cancel();
    ref.read(editorSessionProvider).analysisLink?.cancelAnalysis();
  }

  /// 다시 분석: 화면 밖 분석 연결이 있으면 대기열 맨 앞, 없으면 편집기 안에서
  void _onReanalyzePressed() {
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

  @override
  Widget build(BuildContext context) {
    ref.listen<AutoTrackStatus>(
      autoTrackProvider.select((AutoTrackState state) => state.status),
      (AutoTrackStatus? previous, AutoTrackStatus next) {
        // 실패는 사유·버튼을 바로 보이게 펼침 (옵션 시트를 쓰는 중이면 접은 채), 표시가 사라지면 다음을 위해 접음
        if (next == AutoTrackStatus.failed &&
            !ref.read(editorProvider).isOptionSheetOpen) {
          setState(() => _isExpanded = true);
        }
        if (!_isVisibleStatus(next)) setState(() => _isExpanded = false);
      },
    );
    ref.listen<bool>(
      editorProvider.select((EditorState state) => state.isOptionSheetOpen),
      (_, bool isOptionSheetOpen) {
        if (isOptionSheetOpen) setState(() => _isExpanded = false);
      },
    );
    final AutoTrackState state = ref.watch(autoTrackProvider);
    final bool isOptionSheetOpen = ref.watch(
      editorProvider.select((EditorState state) => state.isOptionSheetOpen),
    );
    // 옵션 시트가 열린 동안은 진행 줄을 접어 영상 영역 확보 (실패는 계속 보임)
    final bool isHiddenBehindSheet =
        isOptionSheetOpen && state.status != AutoTrackStatus.failed;
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: _isVisible(state) && !isHiddenBehindSheet
          ? _buildIndicator(state)
          : const SizedBox.shrink(),
    );
  }

  Widget _buildIndicator(AutoTrackState state) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BsSpacing.screenEdge,
        BsSpacing.xs,
        BsSpacing.screenEdge,
        BsSpacing.xs,
      ),
      child: BsPanel(
        radius: _isExpanded ? BsRadius.inner : BsRadius.pill,
        child: _buildResizing(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _buildPill(state),
              if (_isExpanded)
                Padding(
                  padding: const EdgeInsets.only(
                    left: BsSpacing.lg,
                    right: BsSpacing.lg,
                    bottom: BsSpacing.sm,
                  ),
                  child: EditorAnalysisDetailPanel(
                    state: state,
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

  /// 펼침·접힘 크기 변화 애니메이션
  Widget _buildResizing(Widget child) =>
      BsAnimatedSize(alignment: Alignment.topLeft, child: child);

  /// 접힌 알약 한 줄: 상태 표시 > 문구 > 펼침 화살표 (줄 전체가 버튼, 높이 touchTarget)
  Widget _buildPill(AutoTrackState state) {
    final bool isContinuedAfterClose = ref.watch(
      editorSessionProvider.select(
        (EditorSession session) => session.analysisLink != null,
      ),
    );
    final String label = _toPillLabel(
      state,
      isContinuedAfterClose: isContinuedAfterClose,
    );
    return BsPressable(
      semanticLabel: label,
      semanticValue: _isExpanded ? '펼침' : '접힘',
      onPressed: _onPillPressed,
      child: SizedBox(
        height: BsSizes.touchTarget,
        child: Padding(
          padding: const EdgeInsets.only(
            left: BsSpacing.md,
            right: BsSpacing.sm,
          ),
          child: Row(
            children: <Widget>[
              _buildStatusMark(state),
              const SizedBox(width: BsSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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

  /// 상태 표시: 분석 중 = 진행률 고리(돎), 대기 = 시계, 실패 = 경고
  Widget _buildStatusMark(AutoTrackState state) {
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
    return BsActivityRing(progress: state.progress.fraction);
  }

  /// 실패는 그대로, 초안 타구가 있으면 찾은 수, 그 외 대기·분석 중은 닫기 동작을 붙임
  static String _toPillLabel(
    AutoTrackState state, {
    required bool isContinuedAfterClose,
  }) {
    if (state.status == AutoTrackStatus.failed) {
      return AutoTrackStatusLabels.failedPillLabel;
    }
    if (state.draftShots.isNotEmpty && state.waitingAheadCount == null) {
      return AutoTrackStatusLabels.formatDraftPill(
        state.draftShots.length,
        state.progress,
      );
    }
    return AutoTrackStatusLabels.withCloseBehavior(
      state.waitingAheadCount != null
          ? AutoTrackStatusLabels.waitingPillLabel
          : AutoTrackStatusLabels.formatAnalyzingPill(state.progress),
      isContinuedAfterClose: isContinuedAfterClose,
    );
  }
}
