import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_scrim.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_drag_selection.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_service.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_date_group.dart';
import 'package:ballpen_shot/features/library/domain/shot_line_change.dart';
import 'package:ballpen_shot/features/library/application/shot_line_request_provider.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_line_sheet.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_grid.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_header.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_selection_action_bar.dart';
import 'package:ballpen_shot/presentation/design/components/bs_empty_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_floating_action_switcher.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 보관함 본문: 머리 줄·거르기 칩 > 날짜 묶음별 3열 격자 > 아래 떠 있는 주 버튼
/// 선택 모드(선택 버튼·칸 오래 누르기): 탭 = 고르기, 끌기 = 연속 고르기, 아래 작업 줄 = 다시 분석·즐겨찾기·선 바꾸기·영상 저장·삭제 (분석 카드 숨김)
class ShotLibraryView extends ConsumerStatefulWidget {
  const ShotLibraryView({
    super.key,
    required this.onShotPressed,
    required this.bottomAction,
    this.onExportShotPressed,
    this.onJoinShotsPressed,
    this.onResaveShotsPressed,
    this.onReanalyzeShotsPressed,
    this.analysisCard = const SizedBox.shrink(),
    this.headerTrailing = const SizedBox.shrink(),
    this.filterTrailing = const SizedBox.shrink(),
  });

  final ValueChanged<Shot> onShotPressed;

  // 선택 모드에서 고른 샷 한 개의 영상 저장 (null이면 비활성)
  final ValueChanged<Shot>? onExportShotPressed;
  // 촬영 순서(오래된 것부터)로 넘김
  final ValueChanged<List<Shot>>? onJoinShotsPressed;
  // 고른 여러 샷을 하나씩 다시 저장 (촬영 순서)
  final ValueChanged<List<Shot>>? onResaveShotsPressed;

  // 선택 모드에서 고른 샷 다시 분석 (격자 순서, null이면 비활성)
  final ValueChanged<List<String>>? onReanalyzeShotsPressed;

  // 머리 줄 아래 분석 카드 (볼 것이 없으면 높이 0)
  final Widget analysisCard;

  // 머리 줄 오른쪽 끝, "선택" 앞 (설정 진입 버튼 등)
  final Widget headerTrailing;

  // 필터 줄 오른쪽 끝 (남은 분석 표시)
  final Widget filterTrailing;

  // 선택 모드가 아닐 때 아래에 떠 있는 주 버튼 (영상 고르기)
  final Widget bottomAction;

  @override
  ConsumerState<ShotLibraryView> createState() => _ShotLibraryViewState();
}

class _ShotLibraryViewState extends ConsumerState<ShotLibraryView> {
  static const ShotLibraryService _libraryService = ShotLibraryService();

  // 거르기마다 격자가 따로 (바꾸는 동안 두 격자가 함께 보여 하나를 공유할 수 없음)
  final Map<ShotFilter, ScrollController> _scrollControllerByFilter =
      <ShotFilter, ScrollController>{};
  ShotFilter _filter = ShotFilter.all;
  bool _isSelecting = false;
  Set<String> _selectedShotIds = <String>{};
  // 설정에서 온 선: 선 바꾸기 시트에 미리 골라 둠 (선택 모드가 끝나면 버림)
  ShotLineChange _requestedLineChange = const ShotLineChange();
  // 삭제 직전 사라지는 애니메이션 중인 샷
  Set<String> _removingShotIds = <String>{};
  ShotDragSelection? _dragSelection;
  // 지금 격자에 보이는 샷 (화면 순서, 끌기 범위·작업 대상 계산용)
  List<Shot> _visibleShots = const <Shot>[];

  /// 고른 샷 중 지금 보이는 것 (화면 순서)
  List<Shot> get _selectedShots => <Shot>[
    for (final Shot shot in _visibleShots)
      if (_selectedShotIds.contains(shot.id)) shot,
  ];

  @override
  void dispose() {
    for (final ScrollController controller
        in _scrollControllerByFilter.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onFilterSelected(ShotFilter filter) {
    setState(() {
      _filter = filter;
      _selectedShotIds = <String>{};
    });
  }

  void _setSelecting(bool isSelecting) {
    setState(() {
      _isSelecting = isSelecting;
      _selectedShotIds = <String>{};
      _requestedLineChange = const ShotLineChange();
    });
  }

  /// 지금 거른 샷 전체 고르기 <-> 모두 풀기
  void _onSelectAllPressed() {
    BsHaptics.selection();
    setState(() {
      _selectedShotIds = _selectedShots.length == _visibleShots.length
          ? <String>{}
          : _visibleShotIds.toSet();
    });
  }

  /// 설정 "기존 샷에도 적용": 전체 거르기 > 선택 모드에서 모든 샷 고름
  void _onLineRequested(ShotLineChange change) {
    final ShotLibraryState? library = ref.read(shotLibraryProvider).value;
    if (library == null) return;
    setState(() {
      _filter = ShotFilter.all;
      _isSelecting = true;
      _selectedShotIds = <String>{
        for (final Shot shot in library.shots) shot.id,
      };
      _requestedLineChange = change;
    });
    ref.read(shotLineRequestProvider.notifier).clear();
  }

  /// 선 바꾸기: 예약된 삭제 실행 > 시트 > 적용했으면 선택 모드 종료
  Future<void> _onChangeLinePressed() async {
    final List<Shot> shots = _selectedShots;
    if (shots.isEmpty) return;
    unawaited(ref.read(shotDeletionProvider.notifier).commitPendingDeletion());
    final ShotLibraryState? library = ref.read(shotLibraryProvider).value;
    final bool? isApplied = await ShotLineSheet.show(
      context,
      shots: shots,
      resolveFilePath: (String? path) => library?.resolveFilePath(path),
      initialChange: _requestedLineChange,
    );
    if (isApplied == true && mounted) _setSelecting(false);
  }

  /// 칸 탭: 선택 모드면 고르기·풀기, 아니면 열기
  void _onShotPressed(Shot shot) {
    if (!_isSelecting) {
      widget.onShotPressed(shot);
      return;
    }
    BsHaptics.selection();
    setState(() {
      _selectedShotIds = _selectedShotIds.contains(shot.id)
          ? (<String>{..._selectedShotIds}..remove(shot.id))
          : <String>{..._selectedShotIds, shot.id};
    });
  }

  /// 오래 누름: 선택 모드가 아니면 들어감 > 그 칸부터 끌기 선택 시작
  void _onDragStarted(String shotId) {
    setState(() {
      if (!_isSelecting) {
        _isSelecting = true;
        _selectedShotIds = <String>{};
      }
      final ShotDragSelection dragSelection = ShotDragSelection.start(
        anchorShotId: shotId,
        selectedShotIdsBeforeDrag: _selectedShotIds,
      );
      _dragSelection = dragSelection;
      _selectedShotIds = dragSelection.selectThrough(shotId, _visibleShotIds);
    });
  }

  void _onDragMoved(String shotId) {
    final ShotDragSelection? dragSelection = _dragSelection;
    if (dragSelection == null) return;
    setState(() {
      _selectedShotIds = dragSelection.selectThrough(shotId, _visibleShotIds);
    });
  }

  List<String> get _visibleShotIds => <String>[
    for (final Shot shot in _visibleShots) shot.id,
  ];

  /// 날짜 머리글 버튼: 그날 샷을 모두 골랐으면 모두 풀고, 아니면 모두 고름
  void _onDateGroupSelectionToggled(ShotDateGroup group) {
    final Set<String> groupShotIds = <String>{
      for (final Shot shot in group.shots) shot.id,
    };
    BsHaptics.selection();
    setState(() {
      _selectedShotIds = _selectedShotIds.containsAll(groupShotIds)
          ? _selectedShotIds.difference(groupShotIds)
          : <String>{..._selectedShotIds, ...groupShotIds};
    });
  }

  /// 다시 분석(확인 뒤): 선택 모드 종료 > 받은 동작 실행
  void _onReanalyzeConfirmed(List<Shot> shots) {
    final ValueChanged<List<String>>? onReanalyzeShotsPressed =
        widget.onReanalyzeShotsPressed;
    if (onReanalyzeShotsPressed == null || !mounted) return;
    _setSelecting(false);
    onReanalyzeShotsPressed(<String>[for (final Shot shot in shots) shot.id]);
  }

  /// 영상 저장: 선택 모드 종료 > 한 개면 저장 시트, 여러 개면 하나씩 저장
  void _onExportPressed() {
    final ValueChanged<Shot>? onExportShotPressed = widget.onExportShotPressed;
    final List<Shot> selectedShots = _selectedShots;
    if (selectedShots.length > 1) {
      _setSelecting(false);
      widget.onResaveShotsPressed?.call(_sortByCreated(selectedShots));
      return;
    }
    if (onExportShotPressed == null || selectedShots.isEmpty) return;
    _setSelecting(false);
    onExportShotPressed(selectedShots.single);
  }

  /// 이어 저장: 고른 샷을 촬영 순서로 한 영상에
  void _onJoinPressed() {
    final List<Shot> selectedShots = _selectedShots;
    _setSelecting(false);
    widget.onJoinShotsPressed?.call(_sortByCreated(selectedShots));
  }

  static List<Shot> _sortByCreated(List<Shot> shots) =>
      <Shot>[...shots]
        ..sort((Shot a, Shot b) => a.createdAt.compareTo(b.createdAt));

  /// 삭제: 확인 없이 칸이 줄어들며 사라짐 > 지연 삭제 예약(되돌리기 알림) > 선택 모드 종료
  Future<void> _onDeletePressed() async {
    final Set<String> shotIds = <String>{
      for (final Shot shot in _selectedShots) shot.id,
    };
    if (shotIds.isEmpty || _removingShotIds.isNotEmpty) return;
    setState(() => _removingShotIds = shotIds);
    await Future<void>.delayed(BsMotion.resolve(context, BsMotion.normal));
    if (!mounted) return;
    ref.read(shotDeletionProvider.notifier).scheduleDeletion(shotIds);
    setState(() {
      _removingShotIds = <String>{};
      _isSelecting = false;
      _selectedShotIds = <String>{};
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ShotLineChange?>(shotLineRequestProvider, (
      _,
      ShotLineChange? change,
    ) {
      if (change != null) _onLineRequested(change);
    });
    final ShotLibraryState library =
        ref.watch(shotLibraryProvider).value ?? const ShotLibraryState();
    final Set<String> hiddenShotIds = ref.watch(
      shotDeletionProvider.select(
        (ShotDeletionState deletion) => deletion.hiddenShotIds,
      ),
    );
    final List<ShotDateGroup> dateGroups = _libraryService.groupByDate(
      _libraryService.excludeShots(
        _libraryService.filterShots(library.shots, _filter),
        hiddenShotIds,
      ),
    );
    // 남은 샷이 없으면 시작 화면으로 넘어가는 중
    final bool hasRemainingShots = _libraryService
        .excludeShots(library.shots, hiddenShotIds)
        .isNotEmpty;
    _visibleShots = <Shot>[
      for (final ShotDateGroup group in dateGroups) ...group.shots,
    ];
    return PopScope(
      // 뒤로 가기 제스처: 선택 모드면 선택 모드만 끝냄
      canPop: !_isSelecting,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _setSelecting(false);
      },
      child: SafeArea(
        child: Stack(
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ShotLibraryHeader(
                  filter: _filter,
                  onFilterSelected: _onFilterSelected,
                  isSelecting: _isSelecting,
                  selectedShotCount: _selectedShots.length,
                  trailing: widget.headerTrailing,
                  filterTrailing: widget.filterTrailing,
                  onSelectPressed: () => _setSelecting(true),
                  onFinishSelectionPressed: () => _setSelecting(false),
                  onSelectAllPressed: _onSelectAllPressed,
                  isAllSelected:
                      _visibleShots.isNotEmpty &&
                      _selectedShots.length == _visibleShots.length,
                ),
                BsAnimatedSize(
                  alignment: Alignment.topCenter,
                  child: _isSelecting
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: BsSpacing.screenEdge,
                          ),
                          child: widget.analysisCard,
                        ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: BsMotion.normal,
                    child: dateGroups.isNotEmpty
                        ? _buildGrid(library, dateGroups)
                        : hasRemainingShots
                        ? _buildEmptyFilterMessage(context)
                        : const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: BsBottomScrim(child: _buildBottomAction()),
            ),
          ],
        ),
      ),
    );
  }

  /// 즐겨찾기가 없을 때 가운데 빈 상태 (샷 자체가 없으면 시작 화면이 대신 보임)
  Widget _buildEmptyFilterMessage(BuildContext context) {
    return Padding(
      key: const ValueKey<bool>(false),
      // 아래 떠 있는 버튼을 뺀 영역의 가운데
      padding: const EdgeInsets.only(bottom: BsSizes.floatingBarHeight),
      child: Center(
        child: BsEmptyState(
          illustration: BsIllustrationKind.favoritesEmpty,
          title: AppLocalizations.of(context).libraryNoFavorites,
        ),
      ),
    );
  }

  Widget _buildGrid(ShotLibraryState library, List<ShotDateGroup> dateGroups) {
    return ShotLibraryGrid(
      key: ValueKey<ShotFilter>(_filter),
      library: library,
      dateGroups: dateGroups,
      scrollController: _scrollControllerByFilter.putIfAbsent(
        _filter,
        ScrollController.new,
      ),
      isSelecting: _isSelecting,
      selectedShotIds: _selectedShotIds,
      removingShotIds: _removingShotIds,
      onShotPressed: _onShotPressed,
      onDateGroupSelectionToggled: _onDateGroupSelectionToggled,
      onDragStarted: _onDragStarted,
      onDragMoved: _onDragMoved,
      onDragEnded: () => _dragSelection = null,
    );
  }

  Widget _buildSelectionActions() {
    return ShotSelectionActionBar(
      selectedShots: _selectedShots,
      onChangeLinePressed: _onChangeLinePressed,
      onReanalyzeConfirmed: widget.onReanalyzeShotsPressed == null
          ? null
          : _onReanalyzeConfirmed,
      onSaveVideoPressed: widget.onExportShotPressed == null
          ? null
          : _onExportPressed,
      onDeletePressed: _onDeletePressed,
      onJoinPressed: _onJoinPressed,
      isJoinOffered:
          widget.onJoinShotsPressed != null && ref.watch(isProOfferedProvider),
    );
  }

  /// 아래 떠 있는 요소: 평소에는 받은 버튼, 선택 모드에서는 작업 줄
  Widget _buildBottomAction() {
    return BsFloatingActionSwitcher(
      childKey: ValueKey<bool>(_isSelecting),
      child: _isSelecting ? _buildSelectionActions() : widget.bottomAction,
    );
  }
}
