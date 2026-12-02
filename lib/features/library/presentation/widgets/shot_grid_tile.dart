import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_analysis_badge.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_tile_preview.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_edge.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 격자 칸: 샷 그림 + 분석 상태 딱지 + 즐겨찾기 별 + (선택 모드) 선택 표시, 등장 시 페이드
class ShotGridTile extends StatelessWidget {
  const ShotGridTile({
    super.key,
    required this.shot,
    required this.thumbnailFilePath,
    required this.semanticLabel,
    required this.isSelecting,
    required this.isSelected,
    required this.onPressed,
  });

  final Shot shot;
  final String? thumbnailFilePath;
  final String semanticLabel;
  final bool isSelecting;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: BsMotion.normal,
      curve: BsMotion.curve,
      builder: (BuildContext context, double opacity, Widget? tile) =>
          Opacity(opacity: opacity, child: tile),
      child: BsPressable(
        semanticLabel: semanticLabel,
        isSelected: isSelecting ? isSelected : null,
        onPressed: onPressed,
        child: SizedBox.expand(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(BsRadius.md),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                const ColoredBox(color: BsColors.surface),
                // 그림은 선택 상태가 바뀌어도 다시 그리지 않음
                RepaintBoundary(
                  child: ShotTilePreview(
                    shot: shot,
                    thumbnailFilePath: thumbnailFilePath,
                  ),
                ),
                _buildSelectedScrim(),
                const BsGlassEdge(radius: BsRadius.md),
                _buildAnalysisBadge(),
                if (shot.isFavorite) _buildFavoriteStar(),
                _buildSelectionMark(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 고른 칸은 어둡게 덮어 구분
  Widget _buildSelectedScrim() {
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: isSelecting && isSelected ? 1 : 0,
        duration: BsMotion.fast,
        child: const ColoredBox(color: BsColors.scrim),
      ),
    );
  }

  /// 분석 상태 딱지: 왼쪽 위 (오른쪽 위 선택 표시 자리는 비움)
  Widget _buildAnalysisBadge() {
    return Positioned(
      left: BsSpacing.xs,
      top: BsSpacing.xs,
      right: BsSpacing.xs + BsSizes.selectionMark + BsSpacing.xs,
      child: Align(
        alignment: Alignment.centerLeft,
        child: ShotAnalysisBadge(shot: shot),
      ),
    );
  }

  Widget _buildFavoriteStar() {
    return const Positioned(
      left: BsSpacing.xs,
      bottom: BsSpacing.xs,
      child: Icon(
        Icons.star_rounded,
        size: BsSizes.iconSmall,
        color: BsColors.accent,
        shadows: <Shadow>[
          Shadow(color: BsColors.handleOutline, blurRadius: BsSpacing.xs),
        ],
      ),
    );
  }

  /// 선택 표시: 선택 모드에 들어갈 때 커지며 나타남
  Widget _buildSelectionMark() {
    return Positioned(
      top: BsSpacing.xs,
      right: BsSpacing.xs,
      child: AnimatedScale(
        scale: isSelecting ? 1 : 0,
        duration: BsMotion.normal,
        curve: BsMotion.spring,
        child: BsSelectionMark(isSelected: isSelected),
      ),
    );
  }
}
