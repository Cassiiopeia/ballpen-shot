import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_line_change_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/presentation/design/components/bs_notice_toast.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 샷 삭제 알림 층: 본문 위 아래 주 버튼(남은 수 알약이 보이면 그 위) 가운데에 "샷 3개를 삭제했어요 · 되돌리기"
/// 삭제 알림이 없을 때는 보관함 알림 한 줄(분석 중 편집 저장, 적용 대기 남은 분석 끝)
/// 본문이 시작 화면으로 바뀌어도 유지, 앱이 가려지면(백그라운드) 예약된 삭제를 바로 실행
class ShotDeletionToastLayer extends ConsumerStatefulWidget {
  const ShotDeletionToastLayer({
    super.key,
    required this.child,
    this.onNoticeActionPressed,
    this.onResaveShotsPressed,
  });

  final Widget child;
  // 보관함 알림의 "영상 저장" 버튼: 그 알림의 샷
  final void Function(Shot shot)? onNoticeActionPressed;
  // 선 바꾸기 알림의 "다시 저장": 바꾼 샷 중 갤러리에 저장한 적 있는 것
  final void Function(List<Shot> shots)? onResaveShotsPressed;

  static String formatLineChangeMessage(
    AppLocalizations texts,
    ShotLineChangeResult change,
  ) {
    final int failed = change.failedCount;
    // 선 바꾸기 뒤: 이미 저장한 영상에는 새 선이 들어가지 않음
    if (change.isUndone) {
      return failed == 0
          ? texts.libraryLineRestored
          : texts.libraryLineRestoreFailed(failed);
    }
    if (!change.canUndo) return texts.libraryLineChangeFailed(failed);
    final String changed = texts.libraryLineChanged(change.changedCount);
    return failed == 0
        ? '$changed\n${texts.librarySavedVideoNote}'
        : '$changed · ${texts.libraryLineFailedSuffix(failed)}\n'
              '${texts.librarySavedVideoNote}';
  }

  /// 보관함 알림 종류 > 문구
  static String formatNoticeMessage(
    AppLocalizations texts,
    LibraryNoticeKind kind,
  ) => switch (kind) {
    LibraryNoticeKind.editSavedWhileAnalyzing => texts.libraryNoticeEditSaved,
    LibraryNoticeKind.shotSaved => texts.libraryNoticeShotSaved,
    LibraryNoticeKind.analysisFinishedWithPending =>
      texts.libraryNoticeAnalysisDone,
    LibraryNoticeKind.analysisResumedAfterExit => texts.libraryNoticeResumed,
    LibraryNoticeKind.deleteFailed => texts.libraryNoticeDeleteFailed,
    LibraryNoticeKind.changeFailed => texts.libraryNoticeChangeFailed,
    LibraryNoticeKind.analysisPaused => texts.libraryNoticePaused,
    LibraryNoticeKind.indexRecovered => texts.libraryNoticeRecovered,
    LibraryNoticeKind.joinNeedsMoreShots => texts.libraryNoticeJoinNeedsTwo,
  };

  @override
  ConsumerState<ShotDeletionToastLayer> createState() =>
      _ShotDeletionToastLayerState();
}

class _ShotDeletionToastLayerState
    extends ConsumerState<ShotDeletionToastLayer> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    // 백그라운드에서 강제 종료되기 전에 삭제를 끝냄
    _lifecycleListener = AppLifecycleListener(
      onHide: _commitPendingDeletion,
      onPause: _commitPendingDeletion,
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  void _commitPendingDeletion() {
    ref.read(shotDeletionProvider.notifier).commitPendingDeletion();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned.fill(child: widget.child),
        Positioned(
          left: BsSpacing.screenEdge,
          right: BsSpacing.screenEdge,
          bottom: _calculateToastBottom(),
          child: SafeArea(top: false, child: Center(child: _buildToast())),
        ),
      ],
    );
  }

  void _onSaveVideoPressed(LibraryNotice notice) {
    ref.read(libraryNoticeProvider.notifier).dismiss();
    final Shot? shot = ref
        .read(shotLibraryProvider)
        .value
        ?.findShot(notice.highlightedShotId);
    if (shot != null) widget.onNoticeActionPressed?.call(shot);
  }

  /// 선을 바꾼 샷 중 갤러리에 저장한 적 있는 것 (촬영 순서)
  List<Shot> _findResavableShots(ShotLineChangeResult change) {
    final List<Shot> shots =
        ref.read(shotLibraryProvider).value?.shots ?? const <Shot>[];
    return <Shot>[
      for (final Shot shot in shots)
        if (shot.gallerySavedAt != null &&
            change.previousContentByShotId.containsKey(shot.id))
          shot,
    ]..sort((Shot a, Shot b) => a.createdAt.compareTo(b.createdAt));
  }

  Widget _buildLineToast(AppLocalizations texts, ShotLineChangeResult change) {
    final List<Shot> resavable = widget.onResaveShotsPressed == null
        ? const <Shot>[]
        : _findResavableShots(change);
    return BsNoticeToast(
      key: ValueKey<String>('line-${change.id}'),
      message: ShotDeletionToastLayer.formatLineChangeMessage(texts, change),
      actionLabel: texts.commonUndo,
      isMultilineExpected: true,
      onUndoPressed: change.canUndo
          ? ref.read(shotLineChangeProvider.notifier).undo
          : null,
      secondaryActionLabel: texts.libraryResaveAction,
      onSecondaryPressed: resavable.isEmpty
          ? null
          : () {
              ref.read(shotLineChangeProvider.notifier).dismiss();
              widget.onResaveShotsPressed?.call(resavable);
            },
    );
  }

  /// 알림 아래 끝: 주 버튼 위, 남은 수 알약이 보이면 그 위 (쌓기 간격 같음)
  double _calculateToastBottom() {
    // 남은 분석 수 알약은 제한 대상(무료)에게만 보임
    final bool isRemainingLineVisible = ref.watch(
      featureAccessProvider.select((FeatureAccess access) => access.isLimited),
    );
    return BsSpacing.screenEdge +
        BsSizes.floatingBarHeight +
        BsSpacing.floatingStackGap +
        (isRemainingLineVisible
            ? BsSizes.floatingCountPillHeight + BsSpacing.floatingStackGap
            : 0);
  }

  /// 삭제 알림(되돌릴 수 있는 동안) 먼저, 그다음 선 바꾸기, 없으면 보관함 알림, 바뀌면 페이드
  Widget _buildToast() {
    final UndoableShotDeletion? deletion = ref.watch(
      shotDeletionProvider.select(
        (ShotDeletionState state) => state.undoableDeletion,
      ),
    );
    final LibraryNotice? libraryNotice = ref.watch(libraryNoticeProvider);
    final ShotLineChangeResult? lineChange = ref.watch(shotLineChangeProvider);
    final AppLocalizations texts = AppLocalizations.of(context);
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: switch ((deletion, lineChange, libraryNotice)) {
        (final UndoableShotDeletion deletion, _, _) => BsNoticeToast(
          key: ValueKey<String>('deletion-${deletion.id}'),
          message: deletion.hasRetentionHint
              ? '${texts.libraryDeleted(deletion.shotIds.length)}\n'
                    '${texts.libraryDeletedRetentionHint}'
              : texts.libraryDeleted(deletion.shotIds.length),
          isMultilineExpected: deletion.hasRetentionHint,
          actionLabel: texts.commonUndo,
          onUndoPressed: ref.read(shotDeletionProvider.notifier).undoDeletion,
        ),
        (null, final ShotLineChangeResult finished, _) => _buildLineToast(
          texts,
          finished,
        ),
        (null, null, final LibraryNotice notice) => BsNoticeToast(
          key: ValueKey<String>('notice-${notice.id}'),
          message: ShotDeletionToastLayer.formatNoticeMessage(
            texts,
            notice.kind,
          ),
          actionLabel: texts.commonSaveVideo,
          onUndoPressed: notice.hasSaveVideoAction
              ? () => _onSaveVideoPressed(notice)
              : null,
        ),
        (null, null, null) => const SizedBox.shrink(),
      },
    );
  }
}
