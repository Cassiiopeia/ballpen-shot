import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_video_info_sheet.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_video_info_texts.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 선택 모드 아래 작업 줄: 떠 있는 반투명 패널 5칸(아이콘 위·이름 아래) 다시 분석 · 즐겨찾기 · 선 바꾸기 · 영상 저장 · 정보 + 떨어진 삭제 1칸
/// 0개면 모두 비활성, 영상 저장·정보는 1개일 때만, 다시 분석은 대기·분석 중이 아닌 샷이 있을 때만, 삭제는 위험 색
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
  });

  static const String deleteLabel = '삭제';
  static const String changeLineLabel = '선 바꾸기';
  // 타구 2개 이상 선택했을 때의 영상 저장 버튼
  static const String joinLabel = '이어 저장';
  static const String removeFavoriteSemanticLabel = '즐겨찾기 해제';
  static const String overwriteEditedFlightsMessage = '고친 선이 바뀌어요';

  // 패널 높이: 아래 떠 있는 주 요소 공통 (영상 고르기와 같음)
  static const double barHeight = BsSizes.floatingBarHeight;
  // 왼쪽 패널의 주 동작 칸 수 (삭제 칸과 같은 폭이 되게 flex로 씀)
  static const int _mainActionCount = 5;

  // 고른 샷 (격자 순서)
  final List<Shot> selectedShots;
  // 확인을 거친 다시 분석 (null이면 비활성)
  final ValueChanged<List<Shot>>? onReanalyzeConfirmed;
  // 고른 샷의 선 바꾸기
  final VoidCallback onChangeLinePressed;
  // 고른 샷 한 개 영상 저장 (null이면 비활성)
  final VoidCallback? onSaveVideoPressed;
  final VoidCallback onDeletePressed;
  // 2개 이상 골랐을 때 이어 저장을 보여 주는가
  final bool isJoinOffered;

  static String formatReanalyzeConfirmTitle(int shotCount) => '다시 분석할까요?';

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
    // 주 동작 5칸 패널 + 간격 + 삭제 1칸 패널 (삭제를 떨어뜨리고 위험 색으로 구분)
    return SizedBox(
      height: barHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            flex: _mainActionCount,
            child: _buildBarPanel(<Widget>[
              _buildAction(
                label: BsLabels.reanalyze,
                icon: Icons.refresh_rounded,
                onPressed: canReanalyze
                    ? () => _onReanalyzePressed(context)
                    : null,
              ),
              _buildAction(
                label: BsLabels.favorites,
                semanticLabel: isFavoriteSelection
                    ? removeFavoriteSemanticLabel
                    : BsLabels.favorites,
                icon: isFavoriteSelection
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
                onPressed: hasSelection
                    ? () => ref.read(shotLibraryProvider.notifier).setFavorite(
                        <String>{
                          for (final Shot shot in selectedShots) shot.id,
                        },
                        isFavorite: !isFavoriteSelection,
                      )
                    : null,
              ),
              _buildAction(
                label: changeLineLabel,
                icon: Icons.gesture_rounded,
                onPressed: hasSelection ? onChangeLinePressed : null,
              ),
              ..._buildSingleShotActions(context),
            ]),
          ),
          const SizedBox(width: BsSpacing.sm),
          Expanded(
            child: _buildBarPanel(<Widget>[
              _buildAction(
                label: deleteLabel,
                icon: Icons.delete_outline_rounded,
                onPressed: hasSelection ? onDeletePressed : null,
                foreground: BsColors.danger,
                haptic: BsHaptics.medium,
              ),
            ]),
          ),
        ],
      ),
    );
  }

  /// 1개일 때만 쓰는 칸: 영상 저장, 정보
  List<Widget> _buildSingleShotActions(BuildContext context) {
    final bool isSingleSelection = selectedShots.length == 1;
    final bool isJoin = isJoinOffered && selectedShots.length > 1;
    return <Widget>[
      _buildAction(
        label: isJoin ? joinLabel : BsLabels.saveVideo,
        icon: isJoin ? Icons.video_library_outlined : Icons.download_rounded,
        onPressed: isSingleSelection || isJoin ? onSaveVideoPressed : null,
      ),
      _buildAction(
        label: ShotVideoInfoTexts.actionLabel,
        icon: Icons.info_outline_rounded,
        onPressed: isSingleSelection
            ? () => ShotVideoInfoSheet.show(context, selectedShots.single.id)
            : null,
      ),
    ];
  }

  /// 떠 있는 반투명 면 (선 없음, 큰 둥근 모서리)
  Widget _buildBarPanel(List<Widget> actions) {
    return BsPanel(
      style: BsSurfaceStyle.floatingBar,
      radius: BsRadius.pill,
      child: Row(children: actions),
    );
  }

  /// 다시 분석: 직접 고친 선이 섞였으면 한 번 확인 > 받은 동작
  Future<void> _onReanalyzePressed(BuildContext context) async {
    final ValueChanged<List<Shot>>? onReanalyzeConfirmed =
        this.onReanalyzeConfirmed;
    if (onReanalyzeConfirmed == null) return;
    if (selectedShots.any((Shot shot) => shot.hasUserEditedFlights)) {
      final bool isConfirmed = await showBsConfirmDialog(
        context: context,
        title: formatReanalyzeConfirmTitle(selectedShots.length),
        message: overwriteEditedFlightsMessage,
        confirmLabel: BsLabels.reanalyze,
        cancelLabel: BsLabels.cancel,
        isDestructive: true,
      );
      if (!isConfirmed) return;
    }
    onReanalyzeConfirmed(selectedShots);
  }

  Widget _buildAction({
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
              const SizedBox(height: BsSpacing.xxs),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BsTypography.caption.copyWith(color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
