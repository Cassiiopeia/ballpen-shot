import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/l10n/device_localizations.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_texts.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_number_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_marker_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 수치 그리기 (편집 화면 층·영상 저장 겹침 그림 공용): 착지 점 위 판에 비거리(큰 숫자), 아래 비행 시간
/// 착지 점에 타깃 표식이 있으면 그 위로, 화면 밖이면 안쪽으로 밀어 넣음, 반전돼도 글자는 바로 읽힘
/// 판 크기는 최종 값 기준 (올라가는 동안 폭이 흔들리지 않게)
class ShotNumberPainter extends CustomPainter {
  ShotNumberPainter({
    required this.flights,
    required this.windows,
    required this.markers,
    required this.readPosition,
    required this.isMirrored,
    required this.distanceUnit,
    this.visibleArea = const Rect.fromLTWH(0, 0, 1, 1),
    super.repaint,
  });

  // 크기 기준 영상 폭 (표식과 같음)
  static const double _referenceWidthPixels = 390;
  // 판 안 여백, 착지 점과 간격, 화면 가장자리 간격, 모서리 (영상 폭 390일 때 픽셀)
  static const double _horizontalPadding = 12;
  static const double _verticalPadding = 6;
  static const double _anchorGap = 14;
  static const double _edgeInset = 8;
  static const double _cornerRadius = 14;

  final List<BallFlight> flights;
  final List<ShotNumberWindow> windows;
  final ShotMarkerSettings markers;

  // 매 프레임 현재 영상 시각
  final Duration Function() readPosition;
  final bool isMirrored;
  final DistanceUnit distanceUnit;
  // 저장에 남는 영역 (보이는 방향 0..1), 판은 이 안에 놓임
  final Rect visibleArea;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final Duration time = readPosition();
    final double scale = size.width * visibleArea.width / _referenceWidthPixels;
    for (final ShotNumberWindow window in windows) {
      final double opacity = window.opacityAt(time);
      if (opacity <= 0 || window.flightIndex >= flights.length) continue;
      if (opacity < 1) {
        canvas.saveLayer(
          Offset.zero & size,
          Paint()
            ..color = BsColors.sceneMarkerStroke.withValues(alpha: opacity),
        );
      }
      _drawNumbers(canvas, size, window, time, scale);
      if (opacity < 1) canvas.restore();
    }
  }

  void _drawNumbers(
    Canvas canvas,
    Size size,
    ShotNumberWindow window,
    Duration time,
    double scale,
  ) {
    final BallFlight flight = flights[window.flightIndex];
    final List<({String text, String finalText})> lines = _linesOf(
      window,
      window.progressAt(time),
    );
    final List<TextPainter> painters = <TextPainter>[
      for (final (int lineIndex, ({String text, String finalText}) line)
          in lines.indexed)
        _layoutText(line.text, isHeadline: lineIndex == 0, scale: scale),
    ];
    final Rect plate = _placePlate(
      size,
      flight,
      time,
      _plateSizeOf(lines, scale),
      scale,
    );

    canvas.save();
    // 반전된 캔버스에서 판 가운데 기준 다시 뒤집기
    if (isMirrored) {
      canvas
        ..translate(plate.center.dx, 0)
        ..scale(-1, 1)
        ..translate(-plate.center.dx, 0);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(plate, Radius.circular(_cornerRadius * scale)),
      Paint()..color = BsColors.sceneMarkerLabelFill,
    );
    double top = plate.top + _verticalPadding * scale;
    for (final TextPainter painter in painters) {
      painter.paint(canvas, Offset(plate.center.dx - painter.width / 2, top));
      top += painter.height;
      painter.dispose();
    }
    canvas.restore();
  }

  /// 타구마다 최종 값 판 자리 (올라가기가 끝난 시각 기준, 스코어 판이 피할 영역)
  List<Rect> finalPlatesOn(Size size) {
    final double scale = size.width * visibleArea.width / _referenceWidthPixels;
    return <Rect>[
      for (final ShotNumberWindow window in windows)
        if (window.flightIndex < flights.length)
          _placePlate(
            size,
            flights[window.flightIndex],
            window.countEnd,
            _plateSizeOf(_linesOf(window, 1), scale),
            scale,
          ),
    ];
  }

  /// 줄 2개: 비거리 > 비행 시간 (없는 값은 빠짐, 비행 시간만 있으면 큰 숫자)
  List<({String text, String finalText})> _linesOf(
    ShotNumberWindow window,
    double progress,
  ) {
    final BallFlight flight = flights[window.flightIndex];
    return <({String text, String finalText})>[
      if (flight.carryDistance case final FlightDistance carry)
        (
          text: ShotMarkerTexts.toCountedDistanceLabel(
            carry,
            distanceUnit,
            progress,
          ),
          finalText: ShotMarkerTexts.toDistanceLabel(carry, distanceUnit),
        ),
      if (window.flightTime case final Duration flightTime)
        (
          text: _toFlightTimeLabel(flightTime * progress),
          finalText: _toFlightTimeLabel(flightTime),
        ),
    ];
  }

  /// 비행 시간 > 저장할 때 기기 언어의 글자 (5.6초, 5.6s, 5.6秒)
  String _toFlightTimeLabel(Duration flightTime) => lookupDeviceLocalizations()
      .videoFlightTime(ShotMarkerTexts.toFlightSecondsText(flightTime));

  /// 최종 값 글자에 안 여백을 더한 판 크기
  Size _plateSizeOf(
    List<({String text, String finalText})> lines,
    double scale,
  ) {
    double width = 0;
    double height = _verticalPadding * scale * 2;
    for (final (int lineIndex, ({String text, String finalText}) line)
        in lines.indexed) {
      final TextPainter finalPainter = _layoutText(
        line.finalText,
        isHeadline: lineIndex == 0,
        scale: scale,
      );
      if (finalPainter.width > width) width = finalPainter.width;
      height += finalPainter.height;
      finalPainter.dispose();
    }
    return Size(width + _horizontalPadding * scale * 2, height);
  }

  /// 착지 점(타깃이 있으면 그 꼭대기) 위 가운데, 화면 안으로 제한
  Rect _placePlate(
    Size size,
    BallFlight flight,
    Duration time,
    Size plateSize,
    double scale,
  ) {
    final Offset landing = flight.toFramePosition(
      flight.points.last.position,
      time,
    );
    final double lift =
        _anchorGap * scale +
        ShotMarkerPainter.landingStackHeight(
          flight,
          markers,
          canvasWidth: size.width,
          distanceUnit: distanceUnit,
        );
    final double inset = _edgeInset * scale;
    // 저장 좌표 기준 남는 영역 (좌우 반전이면 가로가 뒤집힘)
    final double areaLeft = isMirrored
        ? 1 - visibleArea.right
        : visibleArea.left;
    final double minimumLeft = areaLeft * size.width + inset;
    final double minimumTop = visibleArea.top * size.height + inset;
    final double left = (landing.dx * size.width - plateSize.width / 2).clamp(
      minimumLeft,
      math.max(
        minimumLeft,
        (areaLeft + visibleArea.width) * size.width - inset - plateSize.width,
      ),
    );
    final double top = (landing.dy * size.height - lift - plateSize.height)
        .clamp(
          minimumTop,
          math.max(
            minimumTop,
            visibleArea.bottom * size.height - inset - plateSize.height,
          ),
        );
    return Offset(left, top) & plateSize;
  }

  static TextPainter _layoutText(
    String text, {
    required bool isHeadline,
    required double scale,
  }) {
    final TextStyle style = isHeadline
        ? BsTypography.largeTitle
        : BsTypography.label;
    return TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(
          color: BsColors.sceneMarkerLabelText,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.linear(scale),
      maxLines: 1,
    )..layout();
  }

  @override
  bool shouldRepaint(ShotNumberPainter oldDelegate) =>
      !identical(oldDelegate.flights, flights) ||
      !listEquals(oldDelegate.windows, windows) ||
      oldDelegate.markers != markers ||
      oldDelegate.isMirrored != isMirrored ||
      oldDelegate.visibleArea != visibleArea ||
      oldDelegate.distanceUnit != distanceUnit;
}
