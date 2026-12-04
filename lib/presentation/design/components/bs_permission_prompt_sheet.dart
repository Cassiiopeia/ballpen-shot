import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_haptics.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_bottom_sheet.dart';
import 'bs_illustration.dart';
import 'bs_pill_button.dart';

/// 권한 시트 표시 (사진 저장 거절, 알림 요청 #152 공통): 버튼을 누르면 가벼운 햅틱 > 시트 닫기 > 그 동작 실행
/// 바깥 탭·끌어내리기로 닫으면 아무 동작도 하지 않음
Future<void> showBsPermissionPromptSheet({
  required BuildContext context,
  required BsIllustrationKind illustration,
  required String title,
  required String message,
  required String primaryLabel,
  required VoidCallback onPrimaryPressed,
  required String secondaryLabel,
  required VoidCallback onSecondaryPressed,
}) {
  return showBsBottomSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) => BsPermissionPromptSheet(
      illustration: illustration,
      title: title,
      message: message,
      primaryLabel: primaryLabel,
      onPrimaryPressed: () {
        BsHaptics.light();
        Navigator.of(sheetContext).pop();
        onPrimaryPressed();
      },
      secondaryLabel: secondaryLabel,
      onSecondaryPressed: () {
        BsHaptics.light();
        Navigator.of(sheetContext).pop();
        onSecondaryPressed();
      },
    ),
  );
}

/// 권한 시트 내용: 그림 > 짧은 제목 > 한 줄 > 주 버튼 > 보조 버튼 (영상 저장 완료 시트와 같은 가운데 정렬·세로 버튼)
class BsPermissionPromptSheet extends StatelessWidget {
  const BsPermissionPromptSheet({
    super.key,
    required this.illustration,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimaryPressed,
    required this.secondaryLabel,
    required this.onSecondaryPressed,
  });

  final BsIllustrationKind illustration;
  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimaryPressed;
  final String secondaryLabel;
  final VoidCallback onSecondaryPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        BsIllustration(
          kind: illustration,
          size: BsSizes.permissionIllustration,
        ),
        const SizedBox(height: BsSpacing.lg),
        Text(title, textAlign: TextAlign.center, style: BsTypography.headline),
        const SizedBox(height: BsSpacing.sm),
        Text(
          message,
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
        const SizedBox(height: BsSpacing.xl),
        BsPillButton(
          label: primaryLabel,
          isExpanded: true,
          isPrimary: true,
          onPressed: onPrimaryPressed,
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: secondaryLabel,
          isExpanded: true,
          onPressed: onSecondaryPressed,
        ),
      ],
    );
  }
}
