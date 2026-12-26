import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 저장 시트의 보조 문구 한 줄
class ExportMessageText extends StatelessWidget {
  const ExportMessageText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Text(
    KoreanLineBreak.keepWordsWhole(message),
    semanticsLabel: message,
    textAlign: TextAlign.center,
    style: BsTypography.body.copyWith(color: BsColors.textSecondary),
  );
}
