import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_fade_scale_route.dart';
import 'bs_glass_panel.dart';
import 'bs_pill_button.dart';

/// 확인 대화상자 표시: 확인 true, 취소·바깥 탭 false
Future<bool> showBsConfirmDialog({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? message,
  bool isDestructive = false,
}) async {
  final bool? isConfirmed = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: cancelLabel,
    barrierColor: BsColors.scrim,
    transitionDuration: BsMotion.normal,
    pageBuilder: (BuildContext dialogContext, _, _) => BsConfirmDialog(
      title: title,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      message: message,
      isDestructive: isDestructive,
    ),
    transitionBuilder: BsFadeScaleRoute.buildFadeScaleTransition,
  );
  return isConfirmed ?? false;
}

/// 확인 대화상자: 유리 패널 안 제목 + 선택 본문 한 줄 + 취소·확인 버튼 쌍
/// 강조는 한 버튼만: 위험 동작(닫기·삭제)은 확인이 경고색, 아니면 확인이 강조색
class BsConfirmDialog extends StatelessWidget {
  const BsConfirmDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    required this.cancelLabel,
    this.message,
    this.isDestructive = false,
  });

  final String title;
  final String confirmLabel;
  final String cancelLabel;
  final String? message;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(BsSpacing.screenEdge),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: BsSizes.dialogMaxWidth),
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: title,
              child: BsGlassPanel(
                padding: const EdgeInsets.all(BsSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: BsTypography.headline,
                    ),
                    if (message != null) ...<Widget>[
                      const SizedBox(height: BsSpacing.sm),
                      Text(
                        message!,
                        textAlign: TextAlign.center,
                        style: BsTypography.body.copyWith(
                          color: BsColors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: BsSpacing.xl),
                    _ConfirmDialogButtons(
                      cancelLabel: cancelLabel,
                      confirmLabel: confirmLabel,
                      isDestructive: isDestructive,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 대화상자 버튼 줄: 취소(false 반환)와 확인(true 반환), 파괴적이면 확인을 위험 색으로
class _ConfirmDialogButtons extends StatelessWidget {
  const _ConfirmDialogButtons({
    required this.cancelLabel,
    required this.confirmLabel,
    required this.isDestructive,
  });

  final String cancelLabel;
  final String confirmLabel;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: BsPillButton(
            label: cancelLabel,
            isExpanded: true,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ),
        const SizedBox(width: BsSpacing.sm),
        Expanded(
          child: BsPillButton(
            label: confirmLabel,
            isExpanded: true,
            isPrimary: !isDestructive,
            isDestructive: isDestructive,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ),
      ],
    );
  }
}
