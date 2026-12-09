import 'package:flutter/widgets.dart';

import '../tokens/bs_labels.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import '../tokens/bs_typography.dart';
import 'bs_panel.dart';
import 'bs_pill_button.dart';

/// 알림 알약: 한 줄 문구 + (있으면) 동작 버튼 ("타구 2를 삭제했어요 · 되돌리기")
/// 면: 영상 위는 videoOverlay, 격자 위는 floatingBar(반투명, 선 없음)
class BsNoticeToast extends StatelessWidget {
  const BsNoticeToast({
    super.key,
    required this.message,
    this.onUndoPressed,
    this.actionLabel = BsLabels.undo,
    this.style = BsSurfaceStyle.floatingBar,
    this.maxLines = 1,
  });

  final String message;
  // null: 문구만 (되돌리기 버튼 없음)
  final VoidCallback? onUndoPressed;
  // 동작 버튼 문구 (되돌리기 외 동작을 권할 때)
  final String actionLabel;
  final BsSurfaceStyle style;
  // 좁은 자리(세로 영상 위)에서 말줄임 대신 줄바꿈할 최대 줄 수
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onUndoPressed = this.onUndoPressed;
    return BsPanel(
      style: style,
      radius: BsRadius.pill,
      padding: EdgeInsets.only(
        left: BsSpacing.lg,
        right: onUndoPressed != null ? BsSpacing.xs : BsSpacing.lg,
        top: BsSpacing.xs,
        bottom: BsSpacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Flexible(
            child: Text(
              message,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: BsTypography.label,
            ),
          ),
          if (onUndoPressed != null) ...<Widget>[
            const SizedBox(width: BsSpacing.xs),
            BsPillButton(
              label: actionLabel,
              isCompact: true,
              onPressed: onUndoPressed,
            ),
          ],
        ],
      ),
    );
  }
}
