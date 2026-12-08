import 'package:flutter/material.dart' show InputDecoration, TextField;
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import '../tokens/bs_typography.dart';
import 'bs_panel.dart';

/// 글 입력칸: 패널 안 입력 (여러 줄이면 줄바꿈 키, 키보드 음성 입력 그대로 사용)
/// style: 화면 위 panel, 시트 안 outlined / isDense: 목록 행 안 짧은 메모용 작은 여백
class BsTextInputField extends StatelessWidget {
  const BsTextInputField({
    super.key,
    required this.controller,
    required this.hint,
    this.minimumLines = 1,
    this.maximumLines = 1,
    this.onChanged,
    this.isDense = false,
    this.isEnabled = true,
    this.style = BsSurfaceStyle.panel,
    this.keyboardType,
    this.isAutofocused = false,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String hint;
  final int minimumLines;
  final int maximumLines;
  final ValueChanged<String>? onChanged;
  final bool isDense;
  final bool isEnabled;
  final BsSurfaceStyle style;
  // 키보드 종류 (null: 여러 줄이면 multiline, 아니면 text)
  final TextInputType? keyboardType;
  // 시트가 뜨자마자 키보드 올림
  final bool isAutofocused;
  // 입력 글자 제한 (숫자만 등)
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final bool isMultiline = maximumLines > 1;
    return BsPanel(
      radius: isDense ? BsRadius.md : BsRadius.lg,
      style: style,
      padding: EdgeInsets.all(isDense ? BsSpacing.md : BsSpacing.lg),
      child: TextField(
        controller: controller,
        enabled: isEnabled,
        minLines: minimumLines,
        maxLines: maximumLines,
        onChanged: onChanged,
        autofocus: isAutofocused,
        inputFormatters: inputFormatters,
        keyboardType:
            keyboardType ??
            (isMultiline ? TextInputType.multiline : TextInputType.text),
        cursorColor: BsColors.accent,
        style: BsTypography.body,
        decoration: InputDecoration.collapsed(
          hintText: hint,
          hintStyle: BsTypography.body.copyWith(color: BsColors.textDisabled),
        ),
      ),
    );
  }
}
