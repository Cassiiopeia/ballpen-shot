import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_service.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_date_group.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_date_group_header.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_grid_tile.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_header.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 보관함 본문: 머리 줄·거르기 칩 > 날짜 묶음별 3열 격자 > 아래 떠 있는 주 버튼
/// 선택 모드에서는 칸 탭이 고르기, 아래 버튼이 "영상 저장"(한 개 골랐을 때) · "삭제"
class ShotLibraryView extends ConsumerStatefulWidget {
  const ShotLibraryView({
    super.key,
    required this.onShotPressed,
    required this.bottomAction,
    this.onExportShotPressed,
    this.queuePanel = const SizedBox.shrink(),
    this.headerTrailing = const SizedBox.shrink(),
  });

  final ValueChanged<Shot> onShotPressed;

  // 선택 모드에서 고른 샷 한 개의 영상 저장 (null이면 버튼 없이 삭제만)
  final ValueChanged<Shot>? onExportShotPressed;

  // 머리 줄 아래 분석 현황 (비면 높이 0)
  final Widget queuePanel;

  // 머리 줄 오른쪽 끝, "선택" 앞 (설정 진입 버튼 등)
  final Widget headerTrailing;

  // 선택 모드가 아닐 때 아래에 떠 있는 주 버튼 (영상 고르기)
  final Widget bottomAction;

  @override
  ConsumerState<ShotLibraryView> createState() => _ShotLibraryViewState();
}

class _ShotLibraryViewState extends ConsumerState<ShotLibraryView> {
  static const ShotLibraryService _libraryService = ShotLibraryService();
  static const int _columnCount = 3;
  // 칸 가로 / 세로 (세로 영상 기준)
  static const double _tileAspectRatio = 3 / 4;
  static const String _deleteLabel = '삭제';
  static const String _noFavoritesMessage = '즐겨찾기한 샷이 없어요';

  ShotFilter _filter = ShotFilter.all;
  bool _isSelecting = false;
  Set<String> _selectedShotIds = <String>{};

  static String _formatDeleteConfirmTitle(int shotCount) =>
      '샷 $shotCount개를 삭제할까요?';

  void _onFilterSelected(ShotFilter filter) {
    setState(() => _filter = filter);
  }

  void _setSelecting(bool isSelecting) {
    setState(() {
      _isSelecting = isSelecting;
      _selectedShotIds = <String>{};
    });
  }

  /// 칸 탭: 선택 모드면 고르기·풀기, 아니면 열기
  void _onShotPressed(Shot shot) {
    if (!_isSelecting) {
      widget.onShotPressed(shot);
      return;
    }
    setState(() {
      _selectedShotIds = _selectedShotIds.contains(shot.id)
          ? (<String>{..._selectedShotIds}..remove(shot.id))
          : <String>{..._selectedShotIds, shot.id};
    });
  }

  /// 삭제: 확인 > 고른 샷 삭제 > 선택 모드 종료
  Future<void> _onDeletePressed() async {
    final Set<String> shotIds = _selectedShotIds;
    final bool isDeleteConfirmed = await showBsConfirmDialog(
      context: context,
      title: _formatDeleteConfirmTitle(shotIds.length),
      confirmLabel: _deleteLabel,
      cancelLabel: BsLabels.cancel,
      isDestructive: true,
    );
    if (!isDeleteConfirmed || !mounted) return;
    _setSelecting(false);
    await ref.read(shotLibraryProvider.notifier).deleteShots(shotIds);
  }

  @override
  Widget build(BuildContext context) {
    final ShotLibraryState library =
        ref.watch(shotLibraryProvider).value ?? const ShotLibraryState();
    final List<ShotDateGroup> dateGroups = _libraryService.groupByDate(
      _libraryService.filterShots(library.shots, _filter),
    );
    return SafeArea(
      child: Stack(
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ShotLibraryHeader(
                filter: _filter,
                onFilterSelected: _onFilterSelected,
                isSelecting: _isSelecting,
                selectedShotCount: _selectedShotIds.length,
                trailing: widget.headerTrailing,
                onSelectPressed: () => _setSelecting(true),
                onCancelSelectionPressed: () => _setSelecting(false),
              ),
              widget.queuePanel,
              Expanded(
                child: AnimatedSwitcher(
                  duration: BsMotion.normal,
                  child: dateGroups.isEmpty
                      ? _buildEmptyFilterMessage()
                      : _buildGrid(library, dateGroups),
                ),
              ),
            ],
          ),
          Positioned(
            left: BsSpacing.screenEdge,
            right: BsSpacing.screenEdge,
            bottom: BsSpacing.screenEdge,
            child: _buildBottomAction(library.shots),
          ),
        ],
      ),
    );
  }

  /// 거른 결과가 없을 때 가운데 한 줄 (샷 자체가 없으면 시작 화면이 대신 보임)
  Widget _buildEmptyFilterMessage() {
    return Center(
      key: const ValueKey<bool>(false),
      child: Text(
        _noFavoritesMessage,
        style: BsTypography.body.copyWith(color: BsColors.textSecondary),
      ),
    );
  }

  /// 날짜 묶음마다 머리글 + 격자 (보이는 칸만 만듦)
  Widget _buildGrid(ShotLibraryState library, List<ShotDateGroup> dateGroups) {
    return CustomScrollView(
      key: ValueKey<ShotFilter>(_filter),
      slivers: <Widget>[
        for (final ShotDateGroup dateGroup in dateGroups) ...<Widget>[
          SliverToBoxAdapter(
            child: ShotDateGroupHeader(
              dateLabel: _libraryService.formatDateHeader(dateGroup.date),
              shotCount: dateGroup.shots.length,
            ),
          ),
          _buildDateGroupGrid(library, dateGroup),
        ],
        // 마지막 줄이 아래 버튼에 가리지 않게
        const SliverToBoxAdapter(
          child: SizedBox(
            height:
                BsSizes.pillButtonHeight + BsSpacing.screenEdge + BsSpacing.xl,
          ),
        ),
      ],
    );
  }

  Widget _buildDateGroupGrid(ShotLibraryState library, ShotDateGroup group) {
    final String dateLabel = _libraryService.formatDateHeader(group.date);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _columnCount,
          mainAxisSpacing: BsSpacing.sm,
          crossAxisSpacing: BsSpacing.sm,
          childAspectRatio: _tileAspectRatio,
        ),
        itemCount: group.shots.length,
        itemBuilder: (BuildContext context, int shotPosition) {
          final Shot shot = group.shots[shotPosition];
          return ShotGridTile(
            key: ValueKey<String>(shot.id),
            shot: shot,
            thumbnailFilePath: library.resolveFilePath(
              shot.thumbnailRelativePath,
            ),
            semanticLabel: '$dateLabel 샷 ${shotPosition + 1}',
            isSelecting: _isSelecting,
            isSelected: _selectedShotIds.contains(shot.id),
            onPressed: () => _onShotPressed(shot),
          );
        },
      ),
    );
  }

  /// 영상 저장: 고른 샷 한 개 > 선택 모드 종료 > 받은 동작 실행 (편집 화면과 같은 저장 시트)
  void _onExportPressed(List<Shot> shots) {
    final ValueChanged<Shot>? onExportShotPressed = widget.onExportShotPressed;
    if (onExportShotPressed == null || _selectedShotIds.length != 1) return;
    final String selectedShotId = _selectedShotIds.single;
    final Shot? selectedShot = shots
        .where((Shot shot) => shot.id == selectedShotId)
        .firstOrNull;
    if (selectedShot == null) return;
    _setSelecting(false);
    onExportShotPressed(selectedShot);
  }

  /// 선택 모드 아래 버튼 줄: 영상 저장(한 개 골랐을 때만 켜짐) + 삭제
  Widget _buildSelectionActions(List<Shot> shots) {
    final Widget deleteButton = BsPillButton(
      label: _deleteLabel,
      isDestructive: true,
      isExpanded: widget.onExportShotPressed != null,
      onPressed: _selectedShotIds.isEmpty ? null : _onDeletePressed,
    );
    if (widget.onExportShotPressed == null) return deleteButton;
    return Row(
      children: <Widget>[
        Expanded(
          child: BsPillButton(
            label: BsLabels.saveVideo,
            icon: Icons.ios_share_rounded,
            isExpanded: true,
            onPressed: _selectedShotIds.length == 1
                ? () => _onExportPressed(shots)
                : null,
          ),
        ),
        const SizedBox(width: BsSpacing.sm),
        Expanded(child: deleteButton),
      ],
    );
  }

  /// 아래 주 버튼: 평소에는 받은 버튼, 선택 모드에서는 영상 저장·삭제
  Widget _buildBottomAction(List<Shot> shots) {
    return AnimatedSwitcher(
      duration: BsMotion.normal,
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: _isSelecting
          ? KeyedSubtree(
              key: const ValueKey<bool>(true),
              child: _buildSelectionActions(shots),
            )
          : KeyedSubtree(
              key: const ValueKey<bool>(false),
              child: widget.bottomAction,
            ),
    );
  }
}
