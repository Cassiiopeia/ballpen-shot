import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Material, MaterialType;
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/phrase_line_break.dart';
import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import '../tokens/bs_typography.dart';
import 'bs_close_when_obsolete.dart';
import 'bs_fade_scale_route.dart';
import 'bs_headline.dart';
import 'bs_panel.dart';
import 'bs_pill_button.dart';

/// 확인 대화상자 표시: 확인 true, 취소·바깥 탭 false
/// isObsolete 가 true 가 되면 스스로 닫히고 false (배경 일이 끝나 물음이 뜻을 잃은 경우)
Future<bool> showBsConfirmDialog({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? message,
  bool isDestructive = false,
  ValueListenable<bool>? isObsolete,
}) async =>
    await showBsChoiceDialog(
      context: context,
      title: title,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      message: message,
      isDestructive: isDestructive,
      isObsolete: isObsolete,
    ) ??
    false;

/// 두 가지 고르기 대화상자 표시: 확인 true, 취소 버튼·스스로 닫힘(isObsolete) false, 바깥 탭 null
Future<bool?> showBsChoiceDialog({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? message,
  bool isDestructive = false,
  ValueListenable<bool>? isObsolete,
}) async {
  final bool? isConfirmed = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: cancelLabel,
    barrierColor: BsColors.scrim,
    transitionDuration: BsMotion.resolve(context, BsMotion.normal),
    pageBuilder: (BuildContext dialogContext, _, _) => BsCloseWhenObsolete(
      isObsolete: isObsolete,
      child: BsConfirmDialog(
        title: title,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        message: message,
        isDestructive: isDestructive,
      ),
    ),
    transitionBuilder: BsFadeScaleRoute.buildFadeScaleTransition,
  );
  return isConfirmed;
}

/// 확인 대화상자: 단색 판 안 제목 + 선택 본문 + 같은 너비 버튼 둘(왼쪽 취소, 오른쪽 확인)
/// 확인이 주 버튼 (위험 동작은 붉은 채움), 취소는 보조 채움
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
  Widget build(BuildContext context) => _DialogPanel(
    title: title,
    message: message,
    actions: <Widget>[
      const SizedBox(height: BsSpacing.xl - BsSpacing.lg),
      _ConfirmDialogButtons(
        cancelLabel: cancelLabel,
        confirmLabel: confirmLabel,
        isDestructive: isDestructive,
      ),
    ],
  );
}

/// 대화상자 버튼: 취소(false 반환) · 확인(true 반환) 한 줄
/// 글자가 반 폭에 안 들어가면 위아래 (확인이 위, 위험 동작은 취소가 위)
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
      onPressed: () => _popOnce(context, false),
    );
    final Widget confirmButton = BsPillButton(
      label: confirmLabel,
      isExpanded: true,
      isPrimary: true,
      isDestructive: isDestructive,
      onPressed: () => _popOnce(context, true),
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // 버튼 한 칸의 글자 폭 (알약 좌우 여백 제외)
        final double labelWidth =
            (constraints.maxWidth - BsSpacing.sm) / 2 - BsSpacing.xl * 2;
        final bool isSideBySide =
            _isFitting(context, cancelLabel, labelWidth) &&
            _isFitting(context, confirmLabel, labelWidth);
        if (!isSideBySide) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              isDestructive ? cancelButton : confirmButton,
              const SizedBox(height: BsSpacing.sm),
              isDestructive ? confirmButton : cancelButton,
            ],
          );
        }
        return Row(
          children: <Widget>[
            Expanded(child: cancelButton),
            const SizedBox(width: BsSpacing.sm),
            Expanded(child: confirmButton),
          ],
        );
      },
    );
  }

  /// 대화상자가 아직 맨 위일 때만 닫음 (닫히는 중에 누르면 아래 화면이 닫히지 않게)
  void _popOnce(BuildContext context, bool isConfirmed) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).pop(isConfirmed);
  }

  /// 현재 글자 배율에서 한 줄로 들어가는지
  bool _isFitting(BuildContext context, String label, double maxWidth) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: label,
        style: DefaultTextStyle.of(context).style.merge(BsTypography.label),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final bool isFitting = painter.width <= maxWidth;
    painter.dispose();
    return isFitting;
  }
}

/// 세 갈래 고르기: primary 주 버튼, secondary 보조 버튼, cancel 취소
enum BsStackedChoice { primary, secondary, cancel }

/// 세 갈래 대화상자 표시 (버튼 위아래 배치), 바깥 탭은 cancel
Future<BsStackedChoice> showBsStackedChoiceDialog({
  required BuildContext context,
  required String title,
  required String primaryLabel,
  required String secondaryLabel,
  required String cancelLabel,
  String? message,
}) async =>
    await showGeneralDialog<BsStackedChoice>(
      context: context,
      barrierDismissible: true,
      barrierLabel: cancelLabel,
      barrierColor: BsColors.scrim,
      transitionDuration: BsMotion.resolve(context, BsMotion.normal),
      pageBuilder: (BuildContext dialogContext, _, _) {
        Widget button(
          String label,
          BsStackedChoice choice, {
          bool isPrimary = false,
          bool isTextOnly = false,
        }) => Padding(
          padding: const EdgeInsets.only(top: BsSpacing.sm),
          child: BsPillButton(
            label: label,
            isExpanded: true,
            isPrimary: isPrimary,
            isTextOnly: isTextOnly,
            onPressed: () => Navigator.of(dialogContext).pop(choice),
          ),
        );
        return _DialogPanel(
          title: title,
          message: message,
          actions: <Widget>[
            button(primaryLabel, BsStackedChoice.primary, isPrimary: true),
            button(secondaryLabel, BsStackedChoice.secondary),
            button(cancelLabel, BsStackedChoice.cancel, isTextOnly: true),
          ],
        );
      },
      transitionBuilder: BsFadeScaleRoute.buildFadeScaleTransition,
    ) ??
    BsStackedChoice.cancel;

/// 대화상자 판: 제목 + 선택 본문 + 버튼 자리 (두 갈래·세 갈래 공통)
class _DialogPanel extends StatelessWidget {
  const _DialogPanel({
    required this.title,
    required this.actions,
    this.message,
  });

  final String title;
  final String? message;
  final List<Widget> actions;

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
                          PhraseLineBreak.apply(message!),
                          semanticsLabel: message,
                          textAlign: TextAlign.center,
                          style: BsTypography.body.copyWith(
                            color: BsColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: BsSpacing.lg),
                      ...actions,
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
