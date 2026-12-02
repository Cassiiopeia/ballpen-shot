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
    ),
    transitionBuilder: BsFadeScaleRoute.buildFadeScaleTransition,
  );
  return isConfirmed ?? false;
}

/// 확인 대화상자: 유리 패널 안 제목 한 줄 + 취소·확인 버튼
class BsConfirmDialog extends StatelessWidget {
  const BsConfirmDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    required this.cancelLabel,
  });

  final String title;
  final String confirmLabel;
  final String cancelLabel;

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
                    const SizedBox(height: BsSpacing.xl),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: BsSpacing.sm,
                      runSpacing: BsSpacing.sm,
                      children: <Widget>[
                        BsPillButton(
                          label: cancelLabel,
                          onPressed: () => Navigator.of(context).pop(false),
                        ),
                        BsPillButton(
                          label: confirmLabel,
                          isPrimary: true,
                          onPressed: () => Navigator.of(context).pop(true),
                        ),
                      ],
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
