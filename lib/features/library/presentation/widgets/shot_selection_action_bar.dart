import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_video_info_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_label_fit.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 선택 모드 아래 작업 줄: 떠 있는 반투명 패널 5칸(아이콘 위·이름 아래) 다시 분석 · 즐겨찾기 · 선 바꾸기 · 영상 저장 · 이어 저장(제공하지 않으면 정보) + 떨어진 삭제 1칸
/// 글자 크기는 모든 칸이 같음: 한 줄 > 낱말 두 줄 > 그래도 작으면 아이콘만
/// 0개면 모두 비활성, 이어 저장은 2개부터(모자라면 흐리게, 누르면 알림), 다시 분석은 대기·분석 중이 아닌 샷이 있을 때만, 삭제는 위험 색
/// 다시 분석은 직접 고친 선이 섞였으면 한 번 확인, 즐겨찾기는 모두 즐겨찾기면 해제·아니면 모두 추가
class ShotSelectionActionBar extends ConsumerWidget {
  const ShotSelectionActionBar({
    super.key,
    required this.selectedShots,
    required this.onReanalyzeConfirmed,
    required this.onChangeLinePressed,
    required this.onSaveVideoPressed,
    required this.onDeletePressed,
    this.isJoinOffered = false,
    this.onJoinPressed,
  });

  // 패널 높이: 아래 떠 있는 주 요소 공통 (영상 고르기와 같음)
  static const double barHeight = BsSizes.floatingBarHeight;
  // 왼쪽 패널의 주 동작 칸 수 (삭제 칸과 같은 폭이 되게 flex로 씀)
  static const int _mainActionCount = 5;
  // 작업 줄 글자 크기 하한 (이보다 작아지면 읽기 어려움)
  static const double _minimumLabelSize = 8.8;

  // 고른 샷 (격자 순서)
  final List<Shot> selectedShots;
  // 확인을 거친 다시 분석 (null이면 비활성)
  final ValueChanged<List<Shot>>? onReanalyzeConfirmed;
  // 고른 샷의 선 바꾸기
  final VoidCallback onChangeLinePressed;
  // 고른 샷 한 개 영상 저장 (null이면 비활성)
  final VoidCallback? onSaveVideoPressed;
  final VoidCallback onDeletePressed;
  // 이어 저장 칸을 둘지 (false: 그 자리에 정보)
  final bool isJoinOffered;
  final VoidCallback? onJoinPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Map<String, ShotAnalysisProgress> progressByShotId = ref.watch(
      shotAnalysisProgressProvider,
    );
    final bool hasSelection = selectedShots.isNotEmpty;
    final bool canReanalyze =
        onReanalyzeConfirmed != null &&
        selectedShots.any(
          (Shot shot) => !progressByShotId.containsKey(shot.id),
        );
    final bool isFavoriteSelection =
        hasSelection && selectedShots.every((Shot shot) => shot.isFavorite);
    final AppLocalizations texts = AppLocalizations.of(context);
    final List<String> labels = <String>[
      _reanalyzeLabel(texts),
      texts.libraryBarFavorite,
      texts.libraryBarLine,
      texts.libraryBarSave,
      isJoinOffered ? texts.libraryBarJoin : texts.libraryBarInfo,
      texts.libraryBarDelete,
    ];
    // 주 동작 5칸 패널 + 간격 + 삭제 1칸 패널 (삭제를 떨어뜨리고 위험 색으로 구분)
    return SizedBox(
      height: barHeight,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final ({double size, int lines})? labelFit = _resolveLabelFit(
            context,
            labels,
            _toLabelSlotWidth(constraints.maxWidth),
          );
          return _buildPanels(
            context,
            ref,
            texts,
            labelFit: labelFit,
            canReanalyze: canReanalyze,
            isFavoriteSelection: isFavoriteSelection,
          );
        },
      ),
    );
  }

  /// 한 칸의 글자 폭: 간격을 뺀 6칸 등분 - 주 동작 판 안쪽 여백 - 옆 칸과의 여백
  double _toLabelSlotWidth(double barWidth) {
    final double mainPanelWidth =
        (barWidth - BsSpacing.sm) * _mainActionCount / (_mainActionCount + 1);
    return (mainPanelWidth - 2 * _mainPanelInset) / _mainActionCount -
        BsSpacing.sm;
  }

  // 주 동작 판의 좌우 안쪽 여백: 끝 칸 글자가 둥근 모서리에 닿지 않게
  static const double _mainPanelInset = BsSpacing.sm;

  /// 모든 칸이 함께 쓰는 글자 크기와 줄 수, null 이면 아이콘만
  ({double size, int lines})? _resolveLabelFit(
    BuildContext context,
    List<String> labels,
    double slotWidth,
  ) {
    final double requestedSize = MediaQuery.textScalerOf(
      context,
    ).scale(BsTypography.caption.fontSize!);
    // 아이콘 아래 남는 높이에 들어가는 글자 크기
    final double textHeight = barHeight - BsSizes.icon - BsSpacing.xxs;
    double fitSize(Iterable<String> pieces, int lines) {
      final double scale = BsLabelFit.toSharedScale(<double>[
        for (final String piece in pieces)
          BsLabelFit.measureWidth(context, piece, BsTypography.caption),
      ], slotWidth);
      final double heightLimit =
          textHeight / (BsTypography.caption.height! * lines);
      return math.min(requestedSize * scale, heightLimit);
    }

    final double oneLineSize = fitSize(labels, 1);
    if (oneLineSize >= _minimumLabelSize) return (size: oneLineSize, lines: 1);
    final double twoLineSize = fitSize(
      labels.expand((String label) => label.split(' ')),
      2,
    );
    if (twoLineSize >= _minimumLabelSize) return (size: twoLineSize, lines: 2);
    return null;
  }

  Widget _buildPanels(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations texts, {
    required ({double size, int lines})? labelFit,
    required bool canReanalyze,
    required bool isFavoriteSelection,
  }) {
    final bool hasSelection = selectedShots.isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          flex: _mainActionCount,
          child: _buildBarPanel(inset: _mainPanelInset, <Widget>[
            _buildAction(
              labelFit: labelFit,
              label: _reanalyzeLabel(texts),
              semanticLabel: _isStartOnly
                  ? texts.analysisStart
                  : texts.commonReanalyze,
              icon: _isStartOnly
                  ? Icons.play_arrow_rounded
                  : Icons.refresh_rounded,
              onPressed: canReanalyze
                  ? () => _onReanalyzePressed(context, texts)
                  : null,
            ),
            _buildAction(
              labelFit: labelFit,
              label: texts.libraryBarFavorite,
              semanticLabel: isFavoriteSelection
                  ? texts.libraryRemoveFavorite
                  : texts.commonFavorites,
              icon: isFavoriteSelection
                  ? Icons.star_rounded
                  : Icons.star_border_rounded,
              onPressed: hasSelection
                  ? () => ref.read(shotLibraryProvider.notifier).setFavorite(
                      <String>{for (final Shot shot in selectedShots) shot.id},
                      isFavorite: !isFavoriteSelection,
                    )
                  : null,
            ),
            _buildAction(
              labelFit: labelFit,
              label: texts.libraryBarLine,
              semanticLabel: texts.libraryLineSheetTitle,
              icon: Icons.gesture_rounded,
              onPressed: hasSelection ? onChangeLinePressed : null,
            ),
            ..._buildSingleShotActions(context, ref, texts, labelFit),
          ]),
        ),
        const SizedBox(width: BsSpacing.sm),
        Expanded(
          child: _buildBarPanel(<Widget>[
            _buildAction(
              labelFit: labelFit,
              label: texts.libraryBarDelete,
              icon: Icons.delete_outline_rounded,
              onPressed: hasSelection ? onDeletePressed : null,
              foreground: BsColors.danger,
              haptic: BsHaptics.medium,
            ),
          ]),
        ),
      ],
    );
  }

  /// 영상 저장(여러 개면 하나씩), 이어 저장 (제공하지 않는 곳은 정보)
  List<Widget> _buildSingleShotActions(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations texts,
    ({double size, int lines})? labelFit,
  ) {
    final bool isSingleSelection = selectedShots.length == 1;
    final bool canJoin = selectedShots.length > 1;
    return <Widget>[
      _buildAction(
        labelFit: labelFit,
        label: texts.libraryBarSave,
        semanticLabel: texts.commonSaveVideo,
        icon: Icons.download_rounded,
        onPressed: selectedShots.isEmpty ? null : onSaveVideoPressed,
      ),
      if (isJoinOffered)
        _buildAction(
          labelFit: labelFit,
          label: texts.libraryBarJoin,
          icon: Icons.video_library_outlined,
          // 모자랄 때도 눌리게 두고 이유를 알림 (무반응이면 고장으로 보임)
          foreground: canJoin ? BsColors.textPrimary : BsColors.textDisabled,
          onPressed: canJoin
              ? onJoinPressed
              : ref.read(libraryNoticeProvider.notifier).showJoinNeedsMoreShots,
        )
      else
        _buildAction(
          labelFit: labelFit,
          label: texts.libraryBarInfo,
          icon: Icons.info_outline_rounded,
          onPressed: isSingleSelection
              ? () => ShotVideoInfoSheet.show(context, selectedShots.single.id)
              : null,
        ),
    ];
  }

  /// 떠 있는 반투명 면 (1px 선, 큰 둥근 모서리)
  Widget _buildBarPanel(List<Widget> actions, {double inset = BsSpacing.xxs}) {
    return BsPanel(
      style: BsSurfaceStyle.floatingBar,
      radius: BsRadius.pill,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: inset),
        child: Row(children: actions),
      ),
    );
  }

  // 고른 샷이 모두 분석 전: 첫 칸이 '분석 시작'
  bool get _isStartOnly =>
      selectedShots.isNotEmpty &&
      selectedShots.every((Shot shot) => shot.isWaitingForAnalysis);

  String _reanalyzeLabel(AppLocalizations texts) =>
      _isStartOnly ? texts.analysisStart : texts.libraryBarReanalyze;

  /// 분석 시작·다시 분석: 직접 고친 선이 바뀔 샷이 섞였으면 한 번 확인 > 받은 동작
  Future<void> _onReanalyzePressed(
    BuildContext context,
    AppLocalizations texts,
  ) async {
    final ValueChanged<List<Shot>>? onReanalyzeConfirmed =
        this.onReanalyzeConfirmed;
    if (onReanalyzeConfirmed == null) return;
    // 분석 전 샷의 선은 분석해도 남음
    if (selectedShots.any(
      (Shot shot) => shot.hasUserEditedFlights && !shot.isWaitingForAnalysis,
    )) {
      final bool isConfirmed = await showBsConfirmDialog(
        context: context,
        title: texts.libraryReanalyzeTitle,
        message: texts.libraryReanalyzeMessage,
        confirmLabel: texts.commonReanalyze,
        cancelLabel: texts.commonCancel,
        isDestructive: true,
      );
      if (!isConfirmed) return;
    }
    onReanalyzeConfirmed(selectedShots);
  }

  Widget _buildAction({
    required ({double size, int lines})? labelFit,
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    String? semanticLabel,
    Color foreground = BsColors.textPrimary,
    void Function() haptic = BsHaptics.light,
  }) {
    return Expanded(
      child: BsPressable(
        semanticLabel: semanticLabel ?? label,
        onPressed: onPressed == null
            ? null
            : () {
                haptic();
                onPressed();
              },
        child: SizedBox(
          width: double.infinity,
          height: barHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: BsSizes.icon, color: foreground),
              if (labelFit != null) ...<Widget>[
                const SizedBox(height: BsSpacing.xxs),
                // 크기를 이미 정했으므로 기기 글자 배율은 다시 곱하지 않음
                Text(
                  labelFit.lines == 1
                      ? label
                      : KoreanLineBreak.keepWordsWhole(label),
                  maxLines: labelFit.lines,
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.noScaling,
                  style: BsLabelFit.scaleStyle(
                    BsTypography.caption.copyWith(color: foreground),
                    labelFit.size / BsTypography.caption.fontSize!,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
