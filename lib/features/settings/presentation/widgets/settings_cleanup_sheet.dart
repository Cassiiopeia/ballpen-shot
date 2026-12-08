import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 임시 파일 정리 확인 시트 > 지우기를 눌렀는지
Future<bool> showSettingsCleanupSheet(
  BuildContext context, {
  required String sizeLabel,
}) async {
  final bool? isConfirmed = await showBsBottomSheet<bool>(
    context: context,
    builder: (BuildContext sheetContext) =>
        SettingsCleanupSheet(sizeLabel: sizeLabel),
  );
  return isConfirmed ?? false;
}

class SettingsCleanupSheet extends StatelessWidget {
  const SettingsCleanupSheet({super.key, required this.sizeLabel});

  final String sizeLabel;

  static const String confirmLabel = '지우기';
  static const String keptNotice = '보관함과 갤러리 영상은 그대로예요';

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsHeadline('임시 파일 $sizeLabel를 지울까요?'),
        const SizedBox(height: BsSpacing.sm),
        Text(
          keptNotice,
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
        const SizedBox(height: BsSpacing.xl),
        BsPillButton(
          label: confirmLabel,
          isExpanded: true,
          isPrimary: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: BsLabels.cancel,
          isExpanded: true,
          isTextOnly: true,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}
