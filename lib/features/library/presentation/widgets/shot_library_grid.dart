import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/library/presentation/shot_date_labels.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_date_group.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_date_group_header.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_drag_select_region.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_grid_tile.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 보관함 격자: 날짜 묶음마다 머리글 + 3열 격자 (보이는 칸만 만듦), 오래 눌러 끌기 선택 영역
/// 선택 상태는 받은 값만 그림 (고르는 규칙은 보관함 본문이 가짐)
class ShotLibraryGrid extends StatelessWidget {
  const ShotLibraryGrid({
    super.key,
    required this.library,
    required this.dateGroups,
    required this.scrollController,
    required this.isSelecting,
    required this.selectedShotIds,
    required this.removingShotIds,
    required this.onShotPressed,
    required this.onDateGroupSelectionToggled,
    required this.onDragStarted,
    required this.onDragMoved,
    required this.onDragEnded,
  });

  static const int _columnCount = 3;
  // 칸 가로 / 세로 (세로 영상 기준)
  static const double _tileAspectRatio = 3 / 4;
  // 칸 배치 (뼈대 화면과 공유)
  static const SliverGridDelegate tileGridDelegate =
      SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _columnCount,
        mainAxisSpacing: BsSpacing.xxs,
        crossAxisSpacing: BsSpacing.xxs,
        childAspectRatio: _tileAspectRatio,
      );
  // 아래 떠 있는 분석 줄 + 주 버튼(또는 작업 줄)이 덮는 높이
  static const double _bottomOverlayHeight =
      BsSizes.floatingStatusBarHeight +
      BsSpacing.floatingStackGap +
      BsSizes.floatingBarHeight +
      BsSpacing.screenEdge;

  final ShotLibraryState library;
  final List<ShotDateGroup> dateGroups;
  final ScrollController scrollController;
  final bool isSelecting;
  final Set<String> selectedShotIds;
  // 삭제 직전 사라지는 중인 샷
  final Set<String> removingShotIds;
  final ValueChanged<Shot> onShotPressed;
  final ValueChanged<ShotDateGroup> onDateGroupSelectionToggled;
  final ValueChanged<String> onDragStarted;
  final ValueChanged<String> onDragMoved;
  final VoidCallback onDragEnded;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return ShotDragSelectRegion(
      scrollController: scrollController,
      bottomOverlayHeight: _bottomOverlayHeight,
      onDragStarted: onDragStarted,
      onDragMoved: onDragMoved,
      onDragEnded: onDragEnded,
      child: CustomScrollView(
        controller: scrollController,
        slivers: <Widget>[
          for (final ShotDateGroup dateGroup in dateGroups) ...<Widget>[
            SliverToBoxAdapter(child: _buildDateGroupHeader(texts, dateGroup)),
            _buildDateGroupGrid(texts, dateGroup),
          ],
          // 마지막 줄이 아래 버튼·작업 줄에 가리지 않게
          const SliverToBoxAdapter(
            child: SizedBox(height: _bottomOverlayHeight + BsSpacing.xl),
          ),
        ],
      ),
    );
  }

  Widget _buildDateGroupHeader(
    AppLocalizations texts,
    ShotDateGroup dateGroup,
  ) {
    return ShotDateGroupHeader(
      dateLabel: ShotDateLabels.formatDateHeader(texts, dateGroup.date),
      shotCount: dateGroup.shots.length,
      onToggleSelectionPressed: isSelecting
          ? () => onDateGroupSelectionToggled(dateGroup)
          : null,
      isWholeGroupSelected: dateGroup.shots.every(
        (Shot shot) => selectedShotIds.contains(shot.id),
      ),
    );
  }

  Widget _buildDateGroupGrid(AppLocalizations texts, ShotDateGroup group) {
    final String dateLabel = ShotDateLabels.formatDateHeader(texts, group.date);
    // 가장자리까지 채운 격자, 칸 사이 2px
    return SliverGrid.builder(
      gridDelegate: tileGridDelegate,
      itemCount: group.shots.length,
      itemBuilder: (BuildContext context, int shotPosition) {
        final Shot shot = group.shots[shotPosition];
        return ShotGridTile(
          key: ValueKey<String>(shot.id),
          shot: shot,
          thumbnailFilePath: library.resolveFilePath(
            shot.thumbnailRelativePath,
          ),
          semanticLabel: texts.libraryShotSemantic(dateLabel, shotPosition + 1),
          isSelecting: isSelecting,
          isSelected: selectedShotIds.contains(shot.id),
          isRemoving: removingShotIds.contains(shot.id),
          onPressed: () => onShotPressed(shot),
        );
      },
    );
  }
}
