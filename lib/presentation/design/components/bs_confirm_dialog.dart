import 'package:flutter/material.dart' show Material, MaterialType;
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import '../tokens/bs_typography.dart';
import 'bs_fade_scale_route.dart';
import 'bs_headline.dart';
import 'bs_panel.dart';
import 'bs_pill_button.dart';

/// 확인 대화상자 표시: 확인 true, 취소·바깥 탭 false
Future<bool> showBsConfirmDialog({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? message,
  bool isDestructive = false,
}) async =>
    await showBsChoiceDialog(
      context: context,
      title: title,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      message: message,
      isDestructive: isDestructive,
    ) ??
    false;

/// 두 가지 고르기 대화상자 표시: 확인 true, 취소 버튼 false, 바깥 탭 null
Future<bool?> showBsChoiceDialog({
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
    transitionDuration: BsMotion.resolve(context, BsMotion.normal),
    pageBuilder: (BuildContext dialogContext, _, _) => BsConfirmDialog(
      title: title,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      message: message,
      isDestructive: isDestructive,
    ),
    transitionBuilder: BsFadeScaleRoute.buildFadeScaleTransition,
  );
  return isConfirmed;
}

/// 확인 대화상자: 단색 판 안 제목 + 선택 본문 + 위아래 버튼 둘
/// 눈에 띄는 버튼은 하나: 위험 동작은 취소가 주 버튼, 확인은 붉은 글자만 / 아니면 확인이 주 버튼, 취소는 회색 글자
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
              child: Material(
                type: MaterialType.transparency,
                child: BsPanel(
                  style: const BsSurfaceStyle(fillColor: BsColors.sheet),
                  padding: const EdgeInsets.all(BsSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      BsHeadline(title),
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
      ),
    );
  }
}

/// 대화상자 버튼 줄(위아래): 취소(false 반환)와 확인(true 반환), 주 버튼은 하나
/// 위험 동작이면 취소가 위 주 버튼, 확인은 아래 붉은 글자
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
    final Widget cancelButton = BsPillButton(
      label: cancelLabel,
      isExpanded: true,
      isPrimary: isDestructive,
      isTextOnly: !isDestructive,
      onPressed: () => Navigator.of(context).pop(false),
    );
    final Widget confirmButton = BsPillButton(
      label: confirmLabel,
      isExpanded: true,
      isPrimary: !isDestructive,
      isDestructive: isDestructive,
      isTextOnly: isDestructive,
      onPressed: () => Navigator.of(context).pop(true),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        isDestructive ? cancelButton : confirmButton,
        const SizedBox(height: BsSpacing.sm),
        isDestructive ? confirmButton : cancelButton,
      ],
    );
  }
}
