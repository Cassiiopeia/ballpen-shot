import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/shot_overlay/application/shot_number_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_number_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';

/// 스코어 판 자리: 궤적 선·수치 판과 겹치지 않는 영상 가장자리 고르기
/// 후보 순서: 고른 위·아래(기본 가로 자리 > 다른 가로 자리) > 반대쪽, 모두 겹치면 겹침이 가장 작은 곳
abstract final class ShotScorecardPlacement {
  /// horizontalLefts: 가로 자리 후보 (앞이 기본), edgeInset: 위·아래 가장자리 간격
  static Offset findOrigin({
    required Size canvasSize,
    required Size plateSize,
    required ScorecardPlacement preferred,
    required List<double> horizontalLefts,
    required double edgeInset,
    required List<Rect> avoidedAreas,
  }) {
    final double top = edgeInset;
    final double bottom = canvasSize.height - edgeInset - plateSize.height;
    final List<double> tops = preferred == ScorecardPlacement.top
        ? <double>[top, bottom]
        : <double>[bottom, top];
    Offset best = Offset(horizontalLefts.first, tops.first);
    double bestOverlap = double.infinity;
    for (final double candidateTop in tops) {
      for (final double left in horizontalLefts) {
        final Rect plate = Offset(left, candidateTop) & plateSize;
        double overlap = 0;
        for (final Rect area in avoidedAreas) {
          final Rect shared = plate.intersect(area);
          overlap += math.max(0, shared.width) * math.max(0, shared.height);
        }
        if (overlap < bestOverlap) {
          best = plate.topLeft;
          bestOverlap = overlap;
        }
        if (bestOverlap == 0) return best;
      }
    }
    return best;
  }
}

/// 판이 피할 화면 영역: 타구 곡선 구간마다 사각 1개 + 수치 판 (재생 시각과 무관해 판이 영상 내내 한자리)
class ShotScorecardAvoidedAreas {
  const ShotScorecardAvoidedAreas({
    this.flights = const <BallFlight>[],
    this.numberWindows = const <ShotNumberWindow>[],
    this.markers = ShotMarkerSettings.hidden,
    this.distanceUnit = DistanceUnit.meter,
  });

  // 피할 것 없음 (모양 카드 미리보기)
  static const ShotScorecardAvoidedAreas none = ShotScorecardAvoidedAreas();

  // 선 굵기·착지 효과 여유 (영상 짧은 변 390일 때 픽셀)
  static const double _lineMarginPixels = 6;
  static const double _referenceShortSidePixels = 390;

  final List<BallFlight> flights;
  final List<ShotNumberWindow> numberWindows;
  final ShotMarkerSettings markers;
  final DistanceUnit distanceUnit;

  /// 화면 좌표 사각 목록 (좌우 반전이면 뒤집힌 자리)
  List<Rect> areasOn(
    Size size, {
    required bool isMirrored,
    Rect visibleArea = const Rect.fromLTWH(0, 0, 1, 1),
  }) {
    final List<Rect> areas = <Rect>[
      ..._lineAreas(size),
      ...ShotNumberPainter(
        flights: flights,
        windows: numberWindows,
        markers: markers,
        readPosition: () => Duration.zero,
        isMirrored: isMirrored,
        distanceUnit: distanceUnit,
        visibleArea: visibleArea,
      ).finalPlatesOn(size),
    ];
    if (!isMirrored) return areas;
    return <Rect>[
      for (final Rect area in areas)
        Rect.fromLTRB(
          size.width - area.right,
          area.top,
          size.width - area.left,
          area.bottom,
        ),
    ];
  }

  // 카메라 움직임은 첫 점·끝 점 시각 두 벌로 덮음
  List<Rect> _lineAreas(Size size) {
    final double margin =
        _lineMarginPixels * size.shortestSide / _referenceShortSidePixels;
    final List<Rect> areas = <Rect>[];
    for (final BallFlight flight in flights) {
      if (flight.points.length < 2) continue;
      for (final Duration time in <Duration>{
        flight.points.first.time,
        flight.points.last.time,
      }) {
        final List<Offset> samples = <Offset>[
          for (final Offset sample in flight.curveSamplesInFrameAt(time))
            Offset(sample.dx * size.width, sample.dy * size.height),
        ];
        for (int index = 1; index < samples.length; index++) {
          areas.add(
            Rect.fromPoints(samples[index - 1], samples[index]).inflate(margin),
          );
        }
      }
    }
    return areas;
  }
}
