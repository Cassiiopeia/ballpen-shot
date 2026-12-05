import 'dart:math' as math;
import 'dart:typed_data';

import 'aligned_region_plane.dart';
import 'foot_roi_settings.dart';
import 'gray_frame.dart';
import 'impact_window.dart';
import 'region_frame.dart';
import 'rest_spot_finder.dart';
import 'spot_contrast.dart';
import 'spot_presence_matcher.dart';
import 'vacated_spot_checks.dart';
import 'vanished_ball.dart';
import 'vanished_ball_input.dart';

/// 사라짐: 이탈 위치(구간 안 순서), 임팩트 전·뒤 존재 비율
typedef _Departure = ({int position, double previousShare, double laterShare});

/// 평면 한 종류(밝기·파랑)의 정렬 평면과 임팩트 전 중앙값 > 정지 공 후보 하나씩 판정
class RestSpotChannel {
  RestSpotChannel(this.input, GrayFrame Function(RegionFrame frame) pickChannel)
    : _planes = <AlignedRegionPlane>[
        for (final (int position, RegionFrame frame) in input.frames.indexed)
          AlignedRegionPlane(
            source: pickChannel(frame),
            originX: input.region.area.left - input.region.readArea.left,
            originY: input.region.area.top - input.region.readArea.top,
            shift: input.region.shifts[position],
          ),
      ] {
    final ImpactWindow window = input.region.window;
    _previousCount = window.positionOf(window.previousEndFrame) + 1;
    _laterStart = window.positionOf(window.laterStartFrame);
    _width = input.region.area.width;
    _height = input.region.area.height;
    previousMedian = GrayFrame(
      width: _width,
      height: _height,
      pixels: PlaneMedian.ofPatch(
        _everyOther(0, _previousCount),
        0,
        0,
        _width,
        _height,
      ),
      timeSeconds: 0,
    );
  }

  final VanishedBallInput input;
  final List<AlignedRegionPlane> _planes;
  late final int _previousCount;
  late final int _laterStart;
  late final int _width;
  late final int _height;
  late final GrayFrame previousMedian;

  List<AlignedRegionPlane> _everyOther(
    int start,
    int end,
  ) => <AlignedRegionPlane>[
    for (int position = start; position < end; position += 2) _planes[position],
  ];

  /// 후보 하나의 판정: 둘레 대비·고립 > 전후 존재와 이탈 프레임 > 사라진 자리 (어느 검사든 걸리면 null)
  VanishedBall? judge(RestSpot spot) {
    final int x = spot.x.round(), y = spot.y.round();
    final int diameter = spot.diameter;
    final double? reference = _measureReference(x, y, diameter);
    if (reference == null) return null;
    final _Departure? departure = _findVanish(
      SpotPresenceMatcher(
        median: previousMedian,
        centerX: x,
        centerY: y,
        diameter: diameter,
        referenceContrast: reference,
      ),
    );
    if (departure == null) return null;
    final ImpactWindow window = input.region.window;
    final int departureFrame = window.frameAt(departure.position);
    final double offsetSeconds =
        departureFrame / input.framesPerSecond - window.impactSeconds;
    if (offsetSeconds < FootRoiSettings.departureBeforeSeconds ||
        offsetSeconds > FootRoiSettings.departureAfterSeconds) {
      return null;
    }
    final double? ground = _checkVacated(x, y, diameter);
    if (ground == null) return null;
    return VanishedBall(
      x: spot.x + input.region.area.left,
      y: spot.y + input.region.area.top,
      diameter: diameter,
      contrast: reference,
      departureFrame: departureFrame,
      referenceFrame: window.previousEndFrame,
      groundCorrelation: ground,
      score:
          ground *
          math.min(reference, FootRoiSettings.fullScoreContrast) /
          FootRoiSettings.fullScoreContrast *
          departure.previousShare *
          (1 - departure.laterShare) *
          spot.fill *
          (1 -
              math.min(
                (offsetSeconds - FootRoiSettings.typicalDepartureOffsetSeconds)
                    .abs(),
                FootRoiSettings.maximumOffsetPenalty,
              )),
    );
  }

  /// 공다운 자리의 둘레 대비 (대비가 모자라거나 고립되지 않았으면 null)
  double? _measureReference(int x, int y, int diameter) {
    final double? reference = SpotContrast.blobStrength(
      previousMedian,
      x,
      y,
      diameter,
      1,
    );
    // 고정 하한보다 작은 점(먼 구도)은 잡티가 많아 대비 하한을 높임 (#228)
    final double minimumContrast =
        diameter < FootRoiSettings.minimumBallDiameter
        ? FootRoiSettings.minimumReferenceContrast *
              FootRoiSettings.smallBallContrastFactor
        : FootRoiSettings.minimumReferenceContrast;
    if (reference == null ||
        reference < minimumContrast ||
        !SpotContrast.isIsolated(previousMedian, x, y, diameter) ||
        !SpotPresenceMatcher.canCut(previousMedian, x, y, diameter)) {
      return null;
    }
    return reference;
  }

  /// 임팩트 전에 있고 뒤에 없는 자리의 이탈 위치 (아니면 null)
  _Departure? _findVanish(SpotPresenceMatcher matcher) {
    final Map<int, bool?> nearby = <int, bool?>{};
    bool? isNearby(int position) => nearby.putIfAbsent(
      position,
      () => matcher.isPresent(
        _planes[position],
        _width,
        _height,
        FootRoiSettings.jitterRadius,
      ),
    );
    final double? previousShare = _share(
      0,
      _previousCount,
      isNearby,
      isRejected: (int present, int absent, int total) =>
          absent > (1 - FootRoiSettings.minimumPreviousPresence) * total,
    );
    if (previousShare == null ||
        previousShare < FootRoiSettings.minimumPreviousPresence) {
      return null;
    }
    final int returnRadius = math.max(
      FootRoiSettings.jitterRadius,
      (FootRoiSettings.returnRadiusRatio * matcher.diameter).toInt(),
    );
    final double? laterShare = _share(
      _laterStart,
      _planes.length,
      (int position) =>
          matcher.isPresent(_planes[position], _width, _height, returnRadius),
      isRejected: (int present, int absent, int total) =>
          present > FootRoiSettings.maximumLaterPresence * total,
    );
    if (laterShare == null ||
        laterShare > FootRoiSettings.maximumLaterPresence) {
      return null;
    }
    final int? position = _findDeparture(isNearby);
    return position == null
        ? null
        : (
            position: position,
            previousShare: previousShare,
            laterShare: laterShare,
          );
  }

  /// 구간의 존재 비율. 이미 떨어질 것이 확정되면 중단, 판정 가능한 프레임이 모자라면 null
  double? _share(
    int start,
    int end,
    bool? Function(int position) isPresentAt, {
    required bool Function(int present, int absent, int total) isRejected,
  }) {
    int present = 0, absent = 0;
    for (int position = start; position < end; position++) {
      final bool? isFound = isPresentAt(position);
      if (isFound == null) continue;
      isFound ? present++ : absent++;
      if (isRejected(present, absent, end - start)) return null;
    }
    final int judged = present + absent;
    return judged < FootRoiSettings.minimumWindowFrames
        ? null
        : present / judged;
  }

  /// 이탈 위치: 바로 앞에는 보였고 이 프레임부터 이어서 안 보이는 마지막 자리 (없으면 null)
  int? _findDeparture(bool? Function(int position) isNearby) {
    for (int position = _planes.length - 1; position > 0; position--) {
      if (isNearby(position) == true || isNearby(position - 1) != true) {
        continue;
      }
      final bool isGone = <int>[
        for (
          int next = position;
          next <
              math.min(
                position + FootRoiSettings.departureMissingFrames,
                _planes.length,
              );
          next++
        )
          next,
      ].every((int next) => isNearby(next) != true);
      if (isGone) return position;
    }
    return null;
  }

  /// 사라진 자리 검사: 남은 대비 > 비켜난 칸 > 둘레 지면 상관. 통과하면 상관값, 아니면 null
  double? _checkVacated(int x, int y, int diameter) {
    final List<AlignedRegionPlane> later = _everyOther(
      _laterStart,
      _planes.length,
    );
    Uint8List? laterPatch(int half) {
      if (x - half < 0 ||
          y - half < 0 ||
          x + half >= _width ||
          y + half >= _height) {
        return null;
      }
      final int side = 2 * half + 1;
      // 자리가 화면 안에 남은 프레임만 (공을 따라 도는 촬영은 뒤 프레임 대부분이 영역 밖, #228)
      final List<AlignedRegionPlane> covering = <AlignedRegionPlane>[
        for (final AlignedRegionPlane plane in later)
          if (plane.isPatchInsideSource(x - half, y - half, side, side)) plane,
      ];
      if (covering.length < FootRoiSettings.minimumVacatedPlanes) return null;
      return PlaneMedian.ofPatch(covering, x - half, y - half, side, side);
    }

    Uint8List previousPatch(int half) {
      final int side = 2 * half + 1;
      final Uint8List patch = Uint8List(side * side);
      for (int row = 0; row < side; row++) {
        patch.setRange(
          row * side,
          (row + 1) * side,
          previousMedian.pixels,
          (y - half + row) * _width + x - half,
        );
      }
      return patch;
    }

    final Uint8List? centerLater = laterPatch(2 * diameter);
    if (centerLater == null) return null;
    final Uint8List centerPrevious = previousPatch(2 * diameter);
    if (VacatedSpotChecks.residualContrast(
              centerPrevious,
              centerLater,
              diameter,
            ) >
            FootRoiSettings.maximumResidualContrast ||
        VacatedSpotChecks.clearedSectorCount(
              centerPrevious,
              centerLater,
              diameter,
            ) >
            FootRoiSettings.maximumClearedSectors) {
      return null;
    }
    final int half = VacatedSpotChecks.groundHalf(diameter);
    final Uint8List? searchPatch = laterPatch(
      half + FootRoiSettings.groundSearchPixels,
    );
    if (searchPatch == null) return null;
    final double ground = VacatedSpotChecks.groundCorrelation(
      previousPatch(half),
      searchPatch,
      diameter,
    );
    return ground < FootRoiSettings.minimumGroundCorrelation ? null : ground;
  }
}
