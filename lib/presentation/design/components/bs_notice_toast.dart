import 'package:flutter/widgets.dart';

import '../tokens/bs_labels.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import '../tokens/bs_typography.dart';
import 'bs_panel.dart';
import 'bs_pill_button.dart';

/// 알림 알약: 한 줄 문구 + (있으면) 되돌리기 버튼 ("타구 2를 삭제했어요 · 되돌리기")
/// 면: 영상 위는 videoOverlay, 격자 위는 floatingBar(반투명, 선 없음)
class BsNoticeToast extends StatelessWidget {
  const BsNoticeToast({
    super.key,
    required this.message,
    this.onUndoPressed,
    this.style = BsSurfaceStyle.floatingBar,
  });

  final String message;
  // null: 문구만 (되돌리기 버튼 없음)
  final VoidCallback? onUndoPressed;
  final BsSurfaceStyle style;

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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BsTypography.label,
            ),
          ),
          if (onUndoPressed != null) ...<Widget>[
            const SizedBox(width: BsSpacing.xs),
            BsPillButton(
              label: BsLabels.undo,
              isCompact: true,
              onPressed: onUndoPressed,
            ),
          ],
        ],
      ),
    );
  }
}
