import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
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
    this.isMultilineExpected = false,
    this.secondaryActionLabel,
    this.onSecondaryPressed,
  });

  final String message;
  // null: 문구만 (되돌리기 버튼 없음)
  final VoidCallback? onUndoPressed;
  // 동작 버튼 문구 (되돌리기 외 동작을 권할 때, null: 되돌리기)
  final String? actionLabel;
  final BsSurfaceStyle style;
  // 보통 글자에서도 세 줄 이상이 될 수 있는 알림 (판 모서리를 씀)
  final bool isMultilineExpected;
  // 두 번째 동작 (있으면 문구 아래에 버튼 두 개를 놓아 좁은 화면·큰 글자에서도 눌림)
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryPressed;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onUndoPressed = this.onUndoPressed;
    final VoidCallback? onSecondaryPressed = this.onSecondaryPressed;
    final bool hasTwoActions =
        onUndoPressed != null && onSecondaryPressed != null;
    final Widget messageText = Text(
      KoreanLineBreak.keepWordsWhole(message),
      semanticsLabel: message,
      // 줄 수 제한 없음: 알림은 끝까지 읽혀야 함 (#960)
      style: BsTypography.label,
    );
    return BsPanel(
      style: style,
      // 여러 줄이 되는 알림은 판 모서리
      radius: isMultilineExpected || BsTypography.isLargeText(context)
          ? BsRadius.card
          : BsRadius.pill,
      padding: EdgeInsets.only(
        left: BsSpacing.lg,
        right: onUndoPressed != null ? BsSpacing.sm : BsSpacing.lg,
        top: BsSpacing.xs,
        bottom: BsSpacing.xs,
      ),
      child: hasTwoActions
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                messageText,
                const SizedBox(height: BsSpacing.xs),
                Wrap(
                  spacing: BsSpacing.xs,
                  runSpacing: BsSpacing.xs,
                  alignment: WrapAlignment.end,
                  children: <Widget>[
                    _buildAction(context, actionLabel, onUndoPressed),
                    _buildAction(
                      context,
                      secondaryActionLabel,
                      onSecondaryPressed,
                    ),
                  ],
                ),
              ],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(child: messageText),
                if (onUndoPressed != null) ...<Widget>[
                  const SizedBox(width: BsSpacing.xs),
                  _buildAction(context, actionLabel, onUndoPressed),
                ],
              ],
            ),
    );
  }

  Widget _buildAction(
    BuildContext context,
    String? label,
    VoidCallback onPressed,
  ) => BsPillButton(
    label: label ?? AppLocalizations.of(context).commonUndo,
    isCompact: true,
    onPressed: onPressed,
  );
}
