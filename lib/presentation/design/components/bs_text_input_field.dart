import 'package:flutter/material.dart' show InputDecoration, TextField, Theme;
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_surface_style.dart';
import '../tokens/bs_typography.dart';
import 'bs_label_fit.dart';
import 'bs_panel.dart';

/// 글 입력칸: 패널 안 입력 (여러 줄이면 줄바꿈 키, 키보드 음성 입력 그대로 사용)
/// style: 화면 위 panel, 시트 안 raised / isDense: 목록 행 안 짧은 메모용 작은 여백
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
    this.shouldShrinkHint = false,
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
  // 좁은 칸: 안내 글이 잘리지 않게 폭에 맞춰 줄임
  final bool shouldShrinkHint;

  @override
  Widget build(BuildContext context) {
    final bool isMultiline = maximumLines > 1;
    return BsPanel(
      radius: BsRadius.inner,
      style: style,
      padding: EdgeInsets.all(isDense ? BsSpacing.md : BsSpacing.lg),
      child: shouldShrinkHint
          ? LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) =>
                  _buildField(
                    isMultiline,
                    BsLabelFit.fitStyle(
                      context,
                      <String>[hint],
                      // 안내 글은 테마 본문 모양(자간)을 물려받으므로 합친 모양으로 잼
                      Theme.of(
                        context,
                      ).textTheme.bodyLarge!.merge(BsTypography.body),
                      constraints.maxWidth,
                    ),
                  ),
            )
          : _buildField(isMultiline, BsTypography.body),
    );
  }

  Widget _buildField(bool isMultiline, TextStyle hintStyle) => TextField(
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
      hintStyle: hintStyle.copyWith(color: BsColors.textMeta),
    ),
  );
}
