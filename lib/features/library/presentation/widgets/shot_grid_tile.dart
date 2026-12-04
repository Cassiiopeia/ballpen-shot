import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_drag_select_region.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_analysis_badge.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_tile_preview.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 격자 칸(모서리 없이 가장자리까지): 샷 그림 + 분석 상태 딱지 + 즐겨찾기 별 + (선택 모드) 선택 표시
/// 등장 시 페이드, 고르면 살짝 축소, 삭제 중이면 줄어들며 사라짐, 끌기 선택용 표식(ShotHitTag)
class ShotGridTile extends StatelessWidget {
  const ShotGridTile({
    super.key,
    required this.shot,
    required this.thumbnailFilePath,
    required this.semanticLabel,
    required this.isSelecting,
    required this.isSelected,
    required this.onPressed,
    this.isRemoving = false,
  });

  final Shot shot;
  final String? thumbnailFilePath;
  final String semanticLabel;
  final bool isSelecting;
  final bool isSelected;
  final VoidCallback onPressed;
  // 삭제 직전 사라지는 중
  final bool isRemoving;

  double get _tileScale {
    if (isRemoving) return BsMotion.exitScale;
    return isSelecting && isSelected ? BsMotion.selectedTileScale : 1;
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: BsMotion.normal,
      curve: BsMotion.curve,
      builder: (BuildContext context, double opacity, Widget? tile) =>
          Opacity(opacity: opacity, child: tile),
      child: MetaData(
        metaData: ShotHitTag(shot.id),
        child: AnimatedOpacity(
          opacity: isRemoving ? 0 : 1,
          duration: BsMotion.normal,
          curve: BsMotion.curve,
          child: AnimatedScale(
            scale: _tileScale,
            duration: BsMotion.normal,
            curve: BsMotion.curve,
            child: _buildPressableTile(),
          ),
        ),
      ),
    );
  }

  Widget _buildPressableTile() {
    return BsPressable(
      semanticLabel: semanticLabel,
      isSelected: isSelecting ? isSelected : null,
      onPressed: onPressed,
      child: SizedBox.expand(
        child: ClipRect(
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
              _buildAnalysisBadge(),
              if (shot.isFavorite) _buildFavoriteStar(),
              _buildSelectionMark(),
            ],
          ),
        ),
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
