import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/l10n/device_localizations.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_scorecard_placement.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_scorecard_texts.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 스코어 표시 그리기 (편집 화면 층·영상 저장 겹침 그림·모양 카드 미리보기 공용): 띠·카드·점수판, 위·아래
/// 크기는 영상 짧은 변 기준 비율, 자리는 고른 위·아래에서 궤적 선·수치 판을 피함, 화면에 고정되는 요소라 좌우 반전 캔버스에서는 통째로 되뒤집어 그림
class ShotScorecardPainter extends CustomPainter {
  ShotScorecardPainter({
    required this.scorecard,
    required this.window,
    required this.readPosition,
    required this.isMirrored,
    this.visibleArea = const Rect.fromLTWH(0, 0, 1, 1),
    this.fixedScale,
    this.avoidedAreas = ShotScorecardAvoidedAreas.none,
    super.repaint,
  });

  // 크기 기준 영상 짧은 변 (가로 영상에서 판이 커지지 않게)
  static const double _referenceShortSidePixels = 390;
  // 영상 가장자리 간격, 안 여백, 줄 간격, 모서리, 칸 최소 폭 (영상 짧은 변 390일 때 픽셀)
  static const double _edgeInset = 12;
  static const double _padding = 10;
  static const double _lineGap = 3;
  static const double _cornerRadius = 12;
  static const double _cellMinimumWidth = 52;
  static const double _bandItemGap = 12;

  final ShotScorecard scorecard;
  // 보이는 구간 (null: 보여 줄 칸 없음)
  final OverlayFadeWindow? window;
  // 매 프레임 현재 영상 시각
  final Duration Function() readPosition;
  final bool isMirrored;
  // 저장에 남는 영역 (보이는 방향 0..1), 판은 이 안에 놓임
  final Rect visibleArea;
  // 모양 카드 미리보기 배율 (null: 영상 짧은 변 비율)
  final double? fixedScale;
  final ShotScorecardAvoidedAreas avoidedAreas;

  // 그리는 동안의 영상 전체 크기와 남는 영역 원점 (피할 영역 좌표 변환)
  Size _fullSize = Size.zero;
  Offset _areaOrigin = Offset.zero;

  @override
  void paint(Canvas canvas, Size size) {
    final double opacity = window?.opacityAt(readPosition()) ?? 0;
    if (opacity <= 0 || size.isEmpty) return;
    canvas.save();
    if (isMirrored) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    // 남는 영역을 하나의 화면으로 보고 그림
    final Rect area = Rect.fromLTRB(
      visibleArea.left * size.width,
      visibleArea.top * size.height,
      visibleArea.right * size.width,
      visibleArea.bottom * size.height,
    );
    _fullSize = size;
    _areaOrigin = area.topLeft;
    canvas.translate(area.left, area.top);
    size = area.size;
    if (opacity < 1) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = BsColors.sceneMarkerStroke.withValues(alpha: opacity),
      );
    }
    final double scale =
        fixedScale ?? size.shortestSide / _referenceShortSidePixels;
    switch (scorecard.style) {
      case ScorecardStyle.band:
        _drawBand(canvas, size, scale);
      case ScorecardStyle.card:
        _drawCard(canvas, size, scale);
      case ScorecardStyle.board:
        _drawBoard(canvas, size, scale);
    }
    if (opacity < 1) canvas.restore();
    canvas.restore();
  }

  /// 띠: 영상 폭 한 줄 (왼쪽 이름·골프장, 오른쪽 숫자 칸), 넘치면 글자를 줄임
  void _drawBand(Canvas canvas, Size size, double scale) {
    final TextPainter title = _layout(
      ShotScorecardTexts.toTitleLine(scorecard),
      BsTypography.label,
      scale,
    );
    final TextPainter summary = _layout(
      ShotScorecardTexts.toSummaryLine(lookupDeviceLocalizations(), scorecard),
      BsTypography.label,
      scale,
    );
    final double contentWidth =
        title.width +
        summary.width +
        (title.width > 0 && summary.width > 0 ? _bandItemGap * scale : 0);
    final double available = size.width - _padding * scale * 2;
    final double fit = math.min(1, available / math.max(1, contentWidth));
    final double height =
        math.max(title.height, summary.height) + _padding * scale * 2;
    final double top = _findOrigin(size, Size(size.width, height), <double>[
      0,
    ], scale).dy;
    canvas.drawRect(
      Rect.fromLTWH(0, top, size.width, height),
      Paint()..color = BsColors.sceneMarkerLabelFill,
    );
    canvas
      ..save()
      ..translate(_padding * scale, top + height / 2)
      ..scale(fit);
    title.paint(canvas, Offset(0, -title.height / 2));
    // 이름이 없으면 숫자 칸을 가운데
    final double summaryLeft = title.width > 0
        ? available / fit - summary.width
        : (available / fit - summary.width) / 2;
    summary.paint(canvas, Offset(summaryLeft, -summary.height / 2));
    canvas.restore();
    title.dispose();
    summary.dispose();
  }

  /// 카드: 왼쪽 구석, 이름(크게) > 골프장 > 홀·파·샷 > 타수(크게)
  void _drawCard(Canvas canvas, Size size, double scale) {
    final String holeLine = ShotScorecardTexts.toSummaryLine(
      lookupDeviceLocalizations(),
      scorecard.copyWith(strokes: () => null),
    );
    final List<TextPainter> lines = <TextPainter>[
      if (scorecard.playerName.isNotEmpty)
        _layout(scorecard.playerName, BsTypography.sectionTitle, scale),
      if (scorecard.courseName.isNotEmpty)
        _layout(scorecard.courseName, BsTypography.meta, scale, isDim: true),
      if (holeLine.isNotEmpty) _layout(holeLine, BsTypography.label, scale),
      if (scorecard.strokes != null)
        _layout(
          ShotScorecardTexts.toStrokesLine(
            lookupDeviceLocalizations(),
            scorecard,
          ),
          BsTypography.largeTitle,
          scale,
        ),
    ];
    final double width =
        lines.fold(
          0.0,
          (double widest, TextPainter line) => math.max(widest, line.width),
        ) +
        _padding * scale * 2;
    final double height =
        lines.fold(
          0.0,
          (double total, TextPainter line) => total + line.height,
        ) +
        _lineGap * scale * (lines.length - 1) +
        _padding * scale * 2;
    final Offset origin = _findOrigin(size, Size(width, height), <double>[
      _edgeInset * scale,
      size.width - _edgeInset * scale - width,
    ], scale);
    _drawPlate(canvas, origin & Size(width, height), scale);
    double top = origin.dy + _padding * scale;
    for (final TextPainter line in lines) {
      line.paint(canvas, Offset(origin.dx + _padding * scale, top));
      top += line.height + _lineGap * scale;
      line.dispose();
    }
  }

  /// 점수판: 가운데 판, 이름·골프장 줄 > 칸 이름·값 격자 (채운 칸만)
  void _drawBoard(Canvas canvas, Size size, double scale) {
    final String titleLine = ShotScorecardTexts.toTitleLine(scorecard);
    final TextPainter? title = titleLine.isEmpty
        ? null
        : _layout(titleLine, BsTypography.label, scale);
    final List<(TextPainter, TextPainter)> cells = <(TextPainter, TextPainter)>[
      for (final ({String label, String text}) cell
          in ShotScorecardTexts.toCells(lookupDeviceLocalizations(), scorecard))
        (
          _layout(cell.label, BsTypography.caption, scale, isDim: true),
          _layout(cell.text, BsTypography.sectionTitle, scale),
        ),
    ];
    final double cellWidth = cells.fold(
      _cellMinimumWidth * scale,
      (double widest, (TextPainter, TextPainter) cell) =>
          math.max(widest, cell.$2.width + _padding * scale * 2),
    );
    final double gridWidth = cellWidth * cells.length;
    final double width = math.max(
      gridWidth,
      (title?.width ?? 0) + _padding * scale * 2,
    );
    final double titleHeight = title == null
        ? 0
        : title.height + _padding * scale;
    final double cellHeight = cells.isEmpty
        ? 0
        : cells.first.$1.height + cells.first.$2.height + _padding * scale;
    final double height =
        titleHeight + cellHeight + (cells.isEmpty ? _padding * scale : 0);
    final Rect plate =
        _findOrigin(size, Size(width, height), <double>[
          (size.width - width) / 2,
          _edgeInset * scale,
          size.width - _edgeInset * scale - width,
        ], scale) &
        Size(width, height);
    _drawPlate(canvas, plate, scale);
    title?.paint(
      canvas,
      Offset(
        plate.center.dx - title.width / 2,
        plate.top + _padding * scale / 2 + _lineGap * scale,
      ),
    );
    final Paint dividerPaint = Paint()
      ..color = BsColors.scorecardDivider
      ..strokeWidth = scale;
    final double gridTop = plate.top + titleHeight;
    final double columnWidth = width / math.max(1, cells.length);
    if (title != null && cells.isNotEmpty) {
      canvas.drawLine(
        Offset(plate.left, gridTop),
        Offset(plate.right, gridTop),
        dividerPaint,
      );
    }
    for (final (int index, (TextPainter label, TextPainter text))
        in cells.indexed) {
      final double centerX = plate.left + columnWidth * (index + 0.5);
      if (index > 0) {
        final double left = plate.left + columnWidth * index;
        canvas.drawLine(
          Offset(left, gridTop),
          Offset(left, plate.bottom),
          dividerPaint,
        );
      }
      final double top = gridTop + _padding * scale / 2;
      label.paint(canvas, Offset(centerX - label.width / 2, top));
      text.paint(canvas, Offset(centerX - text.width / 2, top + label.height));
      label.dispose();
      text.dispose();
    }
    title?.dispose();
  }

  Offset _findOrigin(
    Size canvasSize,
    Size plateSize,
    List<double> horizontalLefts,
    double scale,
  ) => ShotScorecardPlacement.findOrigin(
    canvasSize: canvasSize,
    plateSize: plateSize,
    preferred: scorecard.placement,
    horizontalLefts: horizontalLefts,
    edgeInset: _edgeInset * scale,
    avoidedAreas: <Rect>[
      for (final Rect avoided in avoidedAreas.areasOn(
        _fullSize,
        isMirrored: isMirrored,
        visibleArea: visibleArea,
      ))
        avoided.shift(-_areaOrigin),
    ],
  );

  void _drawPlate(Canvas canvas, Rect plate, double scale) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(plate, Radius.circular(_cornerRadius * scale)),
      Paint()..color = BsColors.sceneMarkerLabelFill,
    );
  }

  static TextPainter _layout(
    String text,
    TextStyle style,
    double scale, {
    bool isDim = false,
  }) => TextPainter(
    text: TextSpan(
      text: text,
      style: style.copyWith(
        color: isDim
            ? BsColors.scorecardSecondaryText
            : BsColors.sceneMarkerLabelText,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.linear(scale),
    maxLines: 1,
  )..layout();

  @override
  bool shouldRepaint(ShotScorecardPainter oldDelegate) =>
      oldDelegate.scorecard != scorecard ||
      oldDelegate.window != window ||
      oldDelegate.isMirrored != isMirrored ||
      oldDelegate.visibleArea != visibleArea ||
      !identical(oldDelegate.avoidedAreas.flights, avoidedAreas.flights) ||
      !listEquals(
        oldDelegate.avoidedAreas.numberWindows,
        avoidedAreas.numberWindows,
      );
}
