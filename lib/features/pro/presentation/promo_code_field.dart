import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/pro/domain/promo_code_text.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_text_input_field.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// Android 코드 입력: 입력 칸 + 붙여넣기 + 적용하기 (링크를 통째로 붙여도 코드만 남김)
class PromoCodeField extends StatefulWidget {
  const PromoCodeField({super.key, required this.onApply});

  final ValueChanged<String> onApply;

  @override
  State<PromoCodeField> createState() => _PromoCodeFieldState();
}

class _PromoCodeFieldState extends State<PromoCodeField> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final ClipboardData? clipboard = await Clipboard.getData(
      Clipboard.kTextPlain,
    );
    final String code = toPromoCodeText(clipboard?.text ?? '');
    if (!mounted || code.isEmpty) return;
    _controller.value = _toEndValue(code);
  }

  static TextEditingValue _toEndValue(String text) => TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: BsTextInputField(
                controller: _controller,
                hint: texts.proCodeHint,
                style: BsSurfaceStyle.raised,
                isAutofocused: false,
                keyboardType: TextInputType.visiblePassword,
                inputFormatters: <TextInputFormatter>[
                  TextInputFormatter.withFunction((
                    TextEditingValue previous,
                    TextEditingValue next,
                  ) {
                    final String code = toPromoCodeText(next.text);
                    return code == next.text ? next : _toEndValue(code);
                  }),
                ],
              ),
            ),
            const SizedBox(width: BsSpacing.xs),
            BsPillButton(
              label: texts.proCodePaste,
              isTextOnly: true,
              onPressed: _paste,
            ),
          ],
        ),
        const SizedBox(height: BsSpacing.sm),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (BuildContext context, TextEditingValue value, _) =>
              BsPillButton(
                label: texts.proCodeApply,
                isExpanded: true,
                isPrimary: true,
                onPressed: value.text.isEmpty
                    ? null
                    : () => widget.onApply(value.text),
              ),
        ),
      ],
    );
  }
}
