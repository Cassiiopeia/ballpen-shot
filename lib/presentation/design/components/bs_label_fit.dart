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
    final TextPainter painter = _createPainter(context, label, style, 1)
      ..layout();
    final double width = painter.width;
    painter.dispose();
    return width;
  }

  /// 주어진 폭에서 maximumLines 줄 안에 다 보이는지
  static bool canFitLines(
    BuildContext context,
    String text,
    TextStyle style, {
    required double maximumWidth,
    required int maximumLines,
  }) {
    if (maximumWidth <= 0) return false;
    final TextPainter painter = _createPainter(
      context,
      text,
      style,
      maximumLines,
    )..layout(maxWidth: maximumWidth);
    final bool canFit = !painter.didExceedMaxLines;
    painter.dispose();
    return canFit;
  }

  static TextPainter _createPainter(
    BuildContext context,
    String text,
    TextStyle style,
    int maximumLines,
  ) {
    TextStyle resolvedStyle = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      resolvedStyle = resolvedStyle.copyWith(fontWeight: FontWeight.bold);
    }
    return TextPainter(
      text: TextSpan(text: text, style: resolvedStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: maximumLines,
    );
  }

  /// 가장 긴 글자가 칸에 들어가는 비율 (모두 들어가면 1)
  static double toSharedScale(Iterable<double> labelWidths, double slotWidth) {
    final double longestWidth = labelWidths.fold(0, math.max);
    if (longestWidth <= slotWidth) return 1;
    return math.max(slotWidth, 0) / longestWidth;
  }

  /// 글들이 모두 폭에 들어가게 줄인 글자 모양
  /// 자간은 글자 크기와 함께 줄지 않아, 줄인 크기로 다시 재서 맞춤
  static TextStyle fitStyle(
    BuildContext context,
    Iterable<String> texts,
    TextStyle style,
    double slotWidth,
  ) {
    double scale = 1;
    for (int attempt = 0; attempt < _fitAttempts; attempt++) {
      final double shrink = toSharedScale(<double>[
        for (final String text in texts)
          measureWidth(context, text, scaleStyle(style, scale)),
      ], slotWidth);
      if (shrink == 1) break;
      scale *= shrink;
    }
    return scaleStyle(style, scale);
  }

  static const int _fitAttempts = 3;

  static TextStyle scaleStyle(TextStyle style, double scale) =>
      scale == 1 ? style : style.copyWith(fontSize: style.fontSize! * scale);
}
