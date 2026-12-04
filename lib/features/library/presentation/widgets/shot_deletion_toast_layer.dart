import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/presentation/design/components/bs_notice_toast.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 샷 삭제 알림 층: 본문 위 아래 주 버튼 바로 위 가운데에 "샷 3개를 삭제했어요 · 되돌리기"
/// 본문이 시작 화면으로 바뀌어도 유지, 앱이 가려지면(백그라운드) 예약된 삭제를 바로 실행
class ShotDeletionToastLayer extends ConsumerStatefulWidget {
  const ShotDeletionToastLayer({super.key, required this.child});

  final Widget child;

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
          bottom:
              BsSpacing.screenEdge + BsSizes.pillButtonHeight + BsSpacing.md,
          child: SafeArea(top: false, child: Center(child: _buildToast())),
        ),
      ],
    );
  }

  /// 되돌릴 수 있는 동안만, 새 삭제면 바꿔 페이드
  Widget _buildToast() {
    final UndoableShotDeletion? deletion = ref.watch(
      shotDeletionProvider.select(
        (ShotDeletionState state) => state.undoableDeletion,
      ),
    );
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: deletion == null
          ? const SizedBox.shrink()
          : BsNoticeToast(
              key: ValueKey<int>(deletion.id),
              message: ShotDeletionToastLayer.formatDeletedMessage(
                deletion.shotIds.length,
              ),
              onUndoPressed: ref
                  .read(shotDeletionProvider.notifier)
                  .undoDeletion,
            ),
    );
  }
}
