import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import '../tokens/bs_typography.dart';

/// 시트·대화상자 가운데 큰 제목
/// 한 줄에서 조금만 넘치면 글자를 줄여 한 줄 유지 (마지막 한 글자만 다음 줄로 떨어지지 않게)
class BsHeadline extends StatelessWidget {
  const BsHeadline(this.title, {super.key});

  final String title;

  // 이 배율까지 넘치면 줄이고, 더 길면 줄바꿈
  static const double _maximumShrinkRatio = 1.2;

  @override
  Widget build(BuildContext context) {
    final Widget headline = Text(
      KoreanLineBreak.keepWordsWhole(title),
      semanticsLabel: title,
      textAlign: TextAlign.center,
      style: BsTypography.headline,
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) =>
          _canFitOneLine(context, constraints.maxWidth)
          ? FittedBox(fit: BoxFit.scaleDown, child: headline)
          : headline,
    );
  }

  /// 가장 긴 줄(문구에 \n 이 있으면 여러 줄)이 줄여서 들어갈 만한지
  bool _canFitOneLine(BuildContext context, double maximumWidth) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: title,
        style: DefaultTextStyle.of(context).style.merge(BsTypography.headline),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final bool canFit = painter.width <= maximumWidth * _maximumShrinkRatio;
    painter.dispose();
    return canFit;
  }
}
