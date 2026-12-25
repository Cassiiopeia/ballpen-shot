import 'package:flutter/widgets.dart';

import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import '../tokens/bs_typography.dart';
import 'bs_panel.dart';
import 'bs_pill_button.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 알림 문구와 선택 동작을 한 판에 배치
/// 면: 영상 위는 videoOverlay, 격자 위는 floatingBar(반투명, 선 없음)
class BsNoticeToast extends StatelessWidget {
  const BsNoticeToast({
    super.key,
    required this.message,
    this.onUndoPressed,
    this.actionLabel,
    this.style = BsSurfaceStyle.floatingBar,
    this.maxLines = 1,
  });

  final String message;
  // null: 문구만 (되돌리기 버튼 없음)
  final VoidCallback? onUndoPressed;
  // 동작 버튼 문구 (되돌리기 외 동작을 권할 때, null: 되돌리기)
  final String? actionLabel;
  final BsSurfaceStyle style;
  // 좁은 자리(세로 영상 위)에서 말줄임 대신 줄바꿈할 최대 줄 수
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onUndoPressed = this.onUndoPressed;
    return BsPanel(
      style: style,
      radius: maxLines > 1 ? BsRadius.card : BsRadius.pill,
      padding: EdgeInsets.only(
        left: BsSpacing.lg,
        right: onUndoPressed != null ? BsSpacing.sm : BsSpacing.lg,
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
              label: actionLabel ?? AppLocalizations.of(context).commonUndo,
              isCompact: true,
              onPressed: onUndoPressed,
            ),
          ],
        ],
      ),
    );
  }
}
