import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/presentation/design/components/bs_notice_toast.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 샷 삭제 알림 층: 본문 위 아래 주 버튼(남은 수 알약·분석 줄이 보이면 그 위) 가운데에 "샷 3개를 삭제했어요 · 되돌리기"
/// 삭제 알림이 없을 때는 보관함 알림 한 줄(분석 중 편집 저장, 적용 대기 남은 분석 끝)
/// 본문이 시작 화면으로 바뀌어도 유지, 앱이 가려지면(백그라운드) 예약된 삭제를 바로 실행
class ShotDeletionToastLayer extends ConsumerStatefulWidget {
  const ShotDeletionToastLayer({
    super.key,
    required this.child,
    this.isAnalysisBarVisible = false,
    this.onNoticeActionPressed,
  });

  final Widget child;
  // 주 버튼 위 분석 줄이 보이는지 (보이면 알림을 그 위로)
  final bool isAnalysisBarVisible;
  // 보관함 알림의 "영상 저장" 버튼: 그 알림의 샷
  final void Function(Shot shot)? onNoticeActionPressed;

  static String formatDeletedMessage(int shotCount) => '샷 $shotCount개를 삭제했어요';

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

  /// 알림 아래 끝: 주 버튼 위, 남은 수 알약·분석 줄이 보이면 그 위 (쌓기 간격 같음)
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
            : 0) +
        (widget.isAnalysisBarVisible
            ? BsSizes.floatingStatusBarHeight + BsSpacing.floatingStackGap
            : 0);
  }

  /// 삭제 알림(되돌릴 수 있는 동안) 먼저, 없으면 보관함 알림, 바뀌면 페이드
  Widget _buildToast() {
    final UndoableShotDeletion? deletion = ref.watch(
      shotDeletionProvider.select(
        (ShotDeletionState state) => state.undoableDeletion,
      ),
    );
    final LibraryNotice? libraryNotice = ref.watch(libraryNoticeProvider);
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: switch ((deletion, libraryNotice)) {
        (final UndoableShotDeletion deletion, _) => BsNoticeToast(
          key: ValueKey<String>('deletion-${deletion.id}'),
          message: ShotDeletionToastLayer.formatDeletedMessage(
            deletion.shotIds.length,
          ),
          onUndoPressed: ref.read(shotDeletionProvider.notifier).undoDeletion,
        ),
        (null, final LibraryNotice notice) => BsNoticeToast(
          key: ValueKey<String>('notice-${notice.id}'),
          message: notice.message,
          actionLabel: BsLabels.saveVideo,
          onUndoPressed: notice.hasSaveVideoAction
              ? () => _onSaveVideoPressed(notice)
              : null,
        ),
        (null, null) => const SizedBox.shrink(),
      },
    );
  }
}
