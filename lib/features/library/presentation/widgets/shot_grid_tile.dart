import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_drag_select_region.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_analysis_status_overlay.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_tile_preview.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_video_info_texts.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 격자 칸(모서리 없이 가장자리까지): 샷 그림 + 분석 상태(아래 막대·왼쪽 아래 표시) + 오른쪽 아래 영상 길이 + 왼쪽 위 즐겨찾기 별 + 오른쪽 위 (선택 모드) 선택 표시
/// 보관함 알림이 가리키는 칸은 테두리 강조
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
          duration: BsMotion.resolve(context, BsMotion.normal),
          curve: BsMotion.curve,
          child: AnimatedScale(
            scale: _tileScale,
            duration: BsMotion.resolve(context, BsMotion.normal),
            curve: BsMotion.curve,
            child: _buildPressableTile(context),
          ),
        ),
      ),
    );
  }

  Widget _buildPressableTile(BuildContext context) {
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
              ShotAnalysisStatusOverlay(shot: shot),
              if (shot.videoInfo case final ShotVideoInfo videoInfo)
                _buildDurationLabel(videoInfo),
              if (shot.isFavorite) _buildFavoriteStar(),
              _buildSelectionMark(context),
              _ShotHighlightRing(shotId: shot.id),
            ],
          ),
        ),
      ),
    );
  }

  /// 즐겨찾기 별: 왼쪽 위 (왼쪽 아래는 분석 표시 자리)
  Widget _buildFavoriteStar() {
    return const Positioned(
      left: BsSpacing.xs,
      top: BsSpacing.xs,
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

  /// 영상 길이: 오른쪽 아래, 분석 막대 위 (왼쪽 아래는 분석 표시 자리)
  Widget _buildDurationLabel(ShotVideoInfo videoInfo) {
    return Positioned(
      right: BsSpacing.xs,
      bottom: BsSpacing.xs + BsSizes.progressBarThickness,
      child: IgnorePointer(
        child: Text(
          ShotVideoInfoTexts.formatTileDuration(videoInfo),
          style: BsTypography.caption.copyWith(
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            shadows: const <Shadow>[
              Shadow(color: BsColors.handleOutline, blurRadius: BsSpacing.xs),
            ],
          ),
        ),
      ),
    );
  }

  /// 선택 표시: 선택 모드에 들어갈 때 커지며 나타남
  Widget _buildSelectionMark(BuildContext context) {
    return Positioned(
      top: BsSpacing.xs,
      right: BsSpacing.xs,
      child: AnimatedScale(
        scale: isSelecting ? 1 : 0,
        duration: BsMotion.resolve(context, BsMotion.normal),
        curve: BsMotion.spring,
        child: BsSelectionMark(isSelected: isSelected),
      ),
    );
  }
}

/// 보관함 알림이 가리키는 칸 테두리 (알림이 사라지면 페이드)
class _ShotHighlightRing extends ConsumerWidget {
  const _ShotHighlightRing({required this.shotId});

  final String shotId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isHighlighted = ref.watch(
      libraryNoticeProvider.select(
        (LibraryNotice? notice) => notice?.highlightedShotId == shotId,
      ),
    );
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: isHighlighted ? 1 : 0,
        duration: BsMotion.resolve(context, BsMotion.normal),
        curve: BsMotion.curve,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: BsColors.accent,
              width: BsSizes.selectionMarkStrokeWidth,
            ),
          ),
        ),
      ),
    );
  }
}
