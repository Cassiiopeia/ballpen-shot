import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_text_input_field.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 의견 입력칸: 유리 패널 안 여러 줄 입력
class FeedbackMessageField extends StatelessWidget {
  const FeedbackMessageField({super.key, required this.controller});

  final TextEditingController controller;

  static const int _minimumLines = 8;
  static const int _maximumLines = 10;

  @override
  Widget build(BuildContext context) {
    return BsTextInputField(
      controller: controller,
      hint: AppLocalizations.of(context).feedbackHint,
      minimumLines: _minimumLines,
      maximumLines: _maximumLines,
    );
  }
}
