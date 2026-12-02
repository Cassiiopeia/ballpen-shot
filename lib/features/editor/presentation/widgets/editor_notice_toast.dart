import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 영상 아래쪽 알림 알약: "타구 2를 삭제했어요 · 되돌리기", 처음 한 번 안내 문구
/// 알림이 바뀌면 페이드, 없으면 자리 차지 없음
class EditorNoticeToast extends ConsumerWidget {
  const EditorNoticeToast({super.key});

  static const String undoLabel = BsLabels.undo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorNotice? notice = ref.watch(editorNoticeProvider);
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: notice == null
          ? const SizedBox.shrink()
          : _buildToast(ref, notice),
    );
  }

  /// 알약 한 개 (아래 자동 감지 알약과 간격을 둠)
  Widget _buildToast(WidgetRef ref, EditorNotice notice) {
    return Padding(
      key: ValueKey<int>(notice.id),
      padding: const EdgeInsets.only(bottom: BsSpacing.sm),
      child: _buildPanel(ref, notice),
    );
  }

  Widget _buildPanel(WidgetRef ref, EditorNotice notice) {
    return BsPanel(
      style: BsSurfaceStyle.videoOverlay,
      radius: BsRadius.pill,
      padding: EdgeInsets.only(
        left: BsSpacing.lg,
        right: notice.isUndoable ? BsSpacing.xs : BsSpacing.lg,
        top: BsSpacing.xs,
        bottom: BsSpacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: Text(
              notice.message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BsTypography.label,
            ),
          ),
          if (notice.isUndoable) ...<Widget>[
            const SizedBox(width: BsSpacing.xs),
            BsPillButton(
              label: undoLabel,
              isCompact: true,
              onPressed: ref.read(editorNoticeProvider.notifier).undoRemoval,
            ),
          ],
        ],
      ),
    );
  }
}
