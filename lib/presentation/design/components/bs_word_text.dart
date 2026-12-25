import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'bs_label_fit.dart';

/// 낱말 중간에서 끊지 않는 글: 띄어쓰기에서만 줄바꿈 > 가장 긴 낱말이 폭보다 길면 글자를 그만큼 줄임
/// 가나·한자가 든 낱말은 원래 글자 단위로 줄이 바뀌므로 줄이지 않음
class BsWordText extends StatelessWidget {
  const BsWordText(this.text, {super.key, required this.style, this.textAlign});

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;

  static final RegExp _kanaOrKanji = RegExp('[\u3040-\u30ff\u3400-\u9fff]');

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints constraints) {
      final double scale = BsLabelFit.toSharedScale(<double>[
        for (final String word in text.split(' '))
          if (!_kanaOrKanji.hasMatch(word))
            BsLabelFit.measureWidth(context, word, style),
      ], constraints.maxWidth);
      return Text(
        KoreanLineBreak.keepWordsWhole(text),
        semanticsLabel: text,
        textAlign: textAlign,
        style: BsLabelFit.scaleStyle(style, scale),
      );
    },
  );
}
