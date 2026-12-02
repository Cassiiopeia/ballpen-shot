import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 의견 입력칸: 유리 패널 안 여러 줄 입력
class FeedbackMessageField extends StatelessWidget {
  const FeedbackMessageField({super.key, required this.controller});

  final TextEditingController controller;

  static const String _hint = '의견이나 불편한 점을 적어 주세요';
  static const int _minimumLines = 5;
  static const int _maximumLines = 10;

  @override
  Widget build(BuildContext context) {
    return BsGlassPanel(
      radius: BsRadius.lg,
      padding: const EdgeInsets.all(BsSpacing.lg),
      child: TextField(
        controller: controller,
        minLines: _minimumLines,
        maxLines: _maximumLines,
        keyboardType: TextInputType.multiline,
        cursorColor: BsColors.accent,
        style: BsTypography.body,
        decoration: InputDecoration.collapsed(
          hintText: _hint,
          hintStyle: BsTypography.body.copyWith(color: BsColors.textDisabled),
        ),
      ),
    );
  }
}
