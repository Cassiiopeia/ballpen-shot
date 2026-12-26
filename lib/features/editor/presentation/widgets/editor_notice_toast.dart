import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/presentation/design/components/bs_notice_toast.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_notice_texts.dart';

/// 영상 아래쪽 알림 알약: "타구 2를 삭제했어요 · 되돌리기"
/// 알림이 바뀌면 페이드, 없으면 자리 차지 없음
/// isAtTop: 위쪽 알림만 그리는 자리인지 (알림의 isAtTop 과 같을 때만 표시)
class EditorNoticeToast extends ConsumerWidget {
  const EditorNoticeToast({super.key, this.isAtTop = false});

  final bool isAtTop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorNotice? notice = ref.watch(editorNoticeProvider);
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: notice == null || notice.isAtTop != isAtTop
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
    return BsNoticeToast(
      message: EditorNoticeTexts.format(
        AppLocalizations.of(ref.context),
        notice.message,
      ),
      isMultilineExpected: true,
      style: BsSurfaceStyle.videoOverlay,
      onUndoPressed: notice.isUndoable
          ? ref.read(editorNoticeProvider.notifier).undoRemoval
          : notice.onAction,
      actionLabel: notice.actionLabel,
    );
  }
}
