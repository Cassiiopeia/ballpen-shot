import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 표식 위 라벨 그림: 말풍선(검정 바탕 + 아래 꼬리) 또는 글자만(어두운 그림자)
/// 좌우 반전 화면에서도 글자는 뒤집히지 않게 라벨 가운데 기준으로 다시 뒤집어 그림
class SceneMarkerLabelPainter {
  // 말풍선 안 여백·꼬리 높이·표식과 간격 (글자 배율 1일 때 픽셀)
  static const double _bubbleHorizontalPadding = 7;
  static const double _bubbleVerticalPadding = 3;
  static const double _bubbleTailHeight = 5;
  static const double _markerGap = 4;
  // 글자만 라벨 그림자 흐림 반경
  static const double _plainShadowBlurRadius = 3;

  final TextPainter _textPainter = TextPainter(
    textDirection: TextDirection.ltr,
    maxLines: 1,
  );
  final Paint _bubblePaint = Paint()..color = BsColors.sceneMarkerLabelFill;

  /// anchorTop: 표식 꼭대기(라벨 꼬리 끝 자리), textScale: 영상 폭·크기 % 배율
  void draw(
    Canvas canvas, {
    required String text,
    required TargetLabelStyle style,
    required Offset anchorTop,
    required double textScale,
    required bool isMirrored,
  }) {
    _layoutText(text, style, textScale);
    canvas.save();
    // 반전된 캔버스에서 라벨 가운데 기준 다시 뒤집기
    if (isMirrored) {
      canvas
        ..translate(anchorTop.dx, 0)
        ..scale(-1, 1)
        ..translate(-anchorTop.dx, 0);
    }
    final Offset bottomCenter = anchorTop.translate(0, -_markerGap * textScale);
    if (style == TargetLabelStyle.bubble) {
      _drawBubble(canvas, bottomCenter, textScale);
    } else {
      _textPainter.paint(
        canvas,
        bottomCenter.translate(-_textPainter.width / 2, -_textPainter.height),
      );
    }
    canvas.restore();
  }

  /// 표식 꼭대기 위로 라벨이 차지하는 높이
  double heightOf(String text, TargetLabelStyle style, double textScale) {
    _layoutText(text, style, textScale);
    final double bubbleHeight = style == TargetLabelStyle.bubble
        ? (_bubbleVerticalPadding * 2 + _bubbleTailHeight) * textScale
        : 0;
    return _markerGap * textScale + _textPainter.height + bubbleHeight;
  }

  void _layoutText(String text, TargetLabelStyle style, double textScale) {
    _textPainter
      ..text = TextSpan(
        text: text,
        style: BsTypography.label.copyWith(
          color: BsColors.sceneMarkerLabelText,
          shadows: style == TargetLabelStyle.plain
              ? <Shadow>[
                  Shadow(
                    color: BsColors.sceneMarkerOutline,
                    blurRadius: _plainShadowBlurRadius * textScale,
                  ),
                ]
              : null,
        ),
      )
      ..textScaler = TextScaler.linear(textScale)
      ..layout();
  }

  /// 말풍선: 둥근 사각 + 아래 가운데 꼬리, 꼬리 끝이 bottomCenter
  void _drawBubble(Canvas canvas, Offset bottomCenter, double textScale) {
    final double tailHeight = _bubbleTailHeight * textScale;
    final Size bubbleSize = Size(
      _textPainter.width + _bubbleHorizontalPadding * textScale * 2,
      _textPainter.height + _bubbleVerticalPadding * textScale * 2,
    );
    final Rect bubble = Rect.fromCenter(
      center: bottomCenter.translate(0, -tailHeight - bubbleSize.height / 2),
      width: bubbleSize.width,
      height: bubbleSize.height,
    );
    final Path bubbleShape = Path()
      ..addRRect(
        RRect.fromRectAndRadius(bubble, Radius.circular(bubble.height / 2)),
      )
      ..moveTo(bottomCenter.dx - tailHeight, bubble.bottom)
      ..lineTo(bottomCenter.dx, bottomCenter.dy)
      ..lineTo(bottomCenter.dx + tailHeight, bubble.bottom)
      ..close();
    canvas.drawPath(bubbleShape, _bubblePaint);
    _textPainter.paint(
      canvas,
      bubble.center.translate(
        -_textPainter.width / 2,
        -_textPainter.height / 2,
      ),
    );
  }
}
