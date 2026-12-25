import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 선택 줄 글자 맞춤: 글자 폭 재기, 한 줄이 함께 쓰는 축소 비율 (칸마다 다른 크기 방지, #813)
abstract final class BsLabelFit {
  /// 지금 글자 설정(크기 배율, 굵은 글자, 언어)으로 그린 한 줄 폭
  static double measureWidth(
    BuildContext context,
    String label,
    TextStyle style,
  ) {
    TextStyle resolvedStyle = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      resolvedStyle = resolvedStyle.copyWith(fontWeight: FontWeight.bold);
    }
    final TextPainter painter = TextPainter(
      text: TextSpan(text: label, style: resolvedStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();
    final double width = painter.width;
    painter.dispose();
    return width;
  }

  /// 가장 긴 글자가 칸에 들어가는 비율 (모두 들어가면 1)
  static double toSharedScale(Iterable<double> labelWidths, double slotWidth) {
    final double longestWidth = labelWidths.fold(0, math.max);
    if (longestWidth <= slotWidth) return 1;
    return math.max(slotWidth, 0) / longestWidth;
  }

  static TextStyle scaleStyle(TextStyle style, double scale) =>
      scale == 1 ? style : style.copyWith(fontSize: style.fontSize! * scale);
}
