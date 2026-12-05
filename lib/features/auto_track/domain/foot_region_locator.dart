import 'dart:math' as math;
import 'dart:typed_data';

import 'foot_roi_settings.dart';
import 'golfer_box_finder.dart';
import 'gray_frame.dart';
import 'impact_window.dart';
import 'plane_shift_estimator.dart';
import 'region_frame.dart';

/// 정렬·관심 영역 입력: 후보 구간, 구간 프레임의 저해상도 회색, 원본 크기
class FootRegionInput {
  const FootRegionInput({
    required this.window,
    required this.motionFrames,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.framesPerSecond,
  });

  final ImpactWindow window;
  // 구간 안 순서
  final List<GrayFrame> motionFrames;
  final int sourceWidth;
  final int sourceHeight;
  final double framesPerSecond;
}

/// 후보 구간의 관심 영역: 기준 프레임 좌표의 영역, 프레임별 이동량(원본 px), 읽을 영역(이동 여유 포함)
class FootRegion {
  const FootRegion({
    required this.window,
    required this.area,
    required this.readArea,
    required this.shifts,
    this.golferHeightPixels,
  });

  final ImpactWindow window;
  final PixelRegion area;
  final PixelRegion readArea;
  // 구간 안 순서
  final List<PlaneShift> shifts;
  // 골퍼 움직임 상자 높이 (원본 px, 모르면 null): 정지 공 지름 하한 기준
  final double? golferHeightPixels;

  /// 정지 공 지름 하한 (px): 골퍼가 작게 찍힌 먼 구도면 골퍼 키에 비례해 낮춤 (#228)
  int get minimumBallDiameter {
    final double? golferHeight = golferHeightPixels;
    if (golferHeight == null) return FootRoiSettings.minimumBallDiameter;
    final int scaled = (golferHeight * FootRoiSettings.ballToGolferHeightRatio)
        .floor();
    return scaled.clamp(
      FootRoiSettings.smallestBallDiameter,
      FootRoiSettings.minimumBallDiameter,
    );
  }
}

/// 후보 구간 하나: 전체 화면 정렬 > 골퍼 상자 > 사람을 뺀 정렬 > 발밑 관심 영역
abstract final class FootRegionLocator {
  // 읽는 영역에 더하는 보간 여유 (px)
  static const int readMarginPixels = 2;

  /// 골퍼가 없거나 영역이 비면 null
  static FootRegion? locate(FootRegionInput input) {
    final ImpactWindow window = input.window;
    final int reference = window.positionOf(window.previousEndFrame);
    // 구간 안 순서: 타구음 기준 시차(초) > 순서
    int positionAt(double offsetSeconds) => window.positionOf(
      ((window.impactSeconds + offsetSeconds) * input.framesPerSecond).round(),
    );
    final int golferFirst = math.max(
      0,
      positionAt(FootRoiSettings.golferStartSeconds),
    );
    final int golferLast = math.min(
      window.frameCount - 1,
      positionAt(FootRoiSettings.golferEndSeconds),
    );
    if (golferLast <= golferFirst) return null;
    // 골퍼 찾기에 필요한 프레임까지만 정렬
    final int alignedFirst = math.min(golferFirst, reference);
    final List<PlaneShift> rough = _alignRange(
      input,
      alignedFirst,
      math.max(golferLast, reference),
      null,
    );
    final int stillLast = _lastBeforeFastPan(
      rough,
      alignedFirst,
      from: reference,
      to: golferLast,
    );
    // 공을 따라 도는 촬영: 골퍼 찾기에서 가장자리 띠를 빼고, 발밑 정렬은 발밑 주변만으로 (화면 전체 평행 이동은 원근 차로 발밑이 밀림)
    final bool isFollowingCamera = stillLast < golferLast;
    final GolferBox? golfer = GolferBoxFinder.find(
      input.motionFrames.sublist(golferFirst, stillLast + 1),
      rough.sublist(golferFirst - alignedFirst, stillLast - alignedFirst + 1),
      isCameraFollowing: isFollowingCamera,
    );
    if (golfer == null) return null;
    final PixelRegion area = _regionAtFeet(golfer, input);
    if (area.width <= 0 || area.height <= 0) return null;
    final Uint8List? golferMask = _golferMask(
      golfer,
      input.motionFrames[reference],
    );
    final Uint8List? mask = isFollowingCamera
        ? _excludeOutsideFeet(golferMask, golfer, area, input)
        : golferMask;
    final List<PlaneShift> shifts = <PlaneShift>[
      for (final PlaneShift shift in _alignRange(
        input,
        0,
        window.frameCount - 1,
        mask,
      ))
        (
          x: shift.x * FootRoiSettings.motionScale,
          y: shift.y * FootRoiSettings.motionScale,
        ),
    ];
    return FootRegion(
      window: window,
      area: area,
      readArea: _expandByShifts(area, shifts, input),
      shifts: shifts,
      golferHeightPixels:
          golfer.height * FootRoiSettings.motionScale.toDouble(),
    );
  }

  /// 기준 프레임 뒤 카메라가 빠르게 돌기 시작하기 직전 순서 (없으면 to)
  /// 공을 따라 도는 촬영은 평행 이동 정렬로 원근 차를 못 지워 가까운 땅 전체가 움직임으로 잡힘 (#228)
  static int _lastBeforeFastPan(
    List<PlaneShift> shifts,
    int shiftsFirst, {
    required int from,
    required int to,
  }) {
    for (int position = from + 1; position <= to; position++) {
      final PlaneShift current = shifts[position - shiftsFirst];
      final PlaneShift previous = shifts[position - 1 - shiftsFirst];
      final double step = math.sqrt(
        math.pow(current.x - previous.x, 2) +
            math.pow(current.y - previous.y, 2),
      );
      if (step > FootRoiSettings.maximumGolferPanPixelsPerFrame) {
        return position - 1;
      }
    }
    return to;
  }

  /// 순서 first..last를 기준 프레임에 직접 정렬 (누적 오차 없음, 이웃 결과를 시작점으로)
  static List<PlaneShift> _alignRange(
    FootRegionInput input,
    int first,
    int last,
    Uint8List? excludedMask,
  ) {
    ShiftPyramid pyramidOf(int position) =>
        ShiftPyramid.build(input.motionFrames[position], excludedMask);
    final int referencePosition = input.window.positionOf(
      input.window.previousEndFrame,
    );
    final ShiftPyramid reference = pyramidOf(referencePosition);
    final List<PlaneShift> shifts = List<PlaneShift>.filled(last - first + 1, (
      x: 0.0,
      y: 0.0,
    ));
    for (final int direction in const <int>[1, -1]) {
      PlaneShift previous = (x: 0, y: 0);
      for (
        int position = referencePosition + direction;
        position >= first && position <= last;
        position += direction
      ) {
        previous = PlaneShiftEstimator.estimate(
          reference,
          pyramidOf(position),
          start: previous,
        );
        shifts[position - first] = previous;
      }
    }
    return shifts;
  }

  /// 골퍼 상자를 정렬에서 제외 (화면 대부분이면 제외하지 않음)
  static Uint8List? _golferMask(GolferBox golfer, GrayFrame reference) {
    final double share =
        golfer.width * golfer.height / (reference.width * reference.height);
    if (share > FootRoiSettings.maximumGolferMaskShare) return null;
    final Uint8List mask = Uint8List(reference.pixels.length);
    for (int row = golfer.top; row < golfer.top + golfer.height; row++) {
      final int start = row * reference.width + golfer.left;
      mask.fillRange(start, start + golfer.width, 1);
    }
    return mask;
  }

  /// 정렬 제외 칸: 골퍼 상자 + 발밑 영역에서 골퍼 키만큼 넓힌 범위 밖 (저해상도)
  static Uint8List _excludeOutsideFeet(
    Uint8List? golferMask,
    GolferBox golfer,
    PixelRegion area,
    FootRegionInput input,
  ) {
    const int scale = FootRoiSettings.motionScale;
    final GrayFrame reference = input.motionFrames.first;
    final int width = reference.width, height = reference.height;
    final int left = (area.left ~/ scale - golfer.height).clamp(0, width);
    final int right = ((area.left + area.width) ~/ scale + golfer.height).clamp(
      0,
      width,
    );
    final int top = (area.top ~/ scale - golfer.height).clamp(0, height);
    final int bottom = ((area.top + area.height) ~/ scale + golfer.height)
        .clamp(0, height);
    final Uint8List mask = Uint8List(width * height);
    for (int row = 0; row < height; row++) {
      for (int column = 0; column < width; column++) {
        final int index = row * width + column;
        final bool isNearFeet =
            column >= left && column < right && row >= top && row < bottom;
        mask[index] = !isNearFeet || (golferMask?[index] ?? 0) == 1 ? 1 : 0;
      }
    }
    return mask;
  }

  /// 골퍼 상자(저해상도) > 발 기준 원본 해상도 영역
  static PixelRegion _regionAtFeet(GolferBox golfer, FootRegionInput input) {
    const int scale = FootRoiSettings.motionScale;
    final double centerX = (golfer.left + golfer.width / 2) * scale;
    final double feet = (golfer.top + golfer.height) * scale.toDouble();
    final double bodyHeight = golfer.height * scale.toDouble();
    return _clip(
      centerX - FootRoiSettings.regionHalfWidthRatio * bodyHeight,
      feet - FootRoiSettings.regionAboveFeetRatio * bodyHeight,
      centerX + FootRoiSettings.regionHalfWidthRatio * bodyHeight,
      feet +
          math.max(
            FootRoiSettings.regionBelowFeetRatio * bodyHeight,
            FootRoiSettings.minimumRegionBelowFeetPixels,
          ),
      input,
    );
  }

  static PixelRegion _expandByShifts(
    PixelRegion area,
    List<PlaneShift> shifts,
    FootRegionInput input,
  ) {
    double lowX = 0, highX = 0, lowY = 0, highY = 0;
    for (final PlaneShift shift in shifts) {
      lowX = math.min(lowX, shift.x);
      highX = math.max(highX, shift.x);
      lowY = math.min(lowY, shift.y);
      highY = math.max(highY, shift.y);
    }
    return _clip(
      area.left + lowX - readMarginPixels,
      area.top + lowY - readMarginPixels,
      area.left + area.width + highX + readMarginPixels,
      area.top + area.height + highY + readMarginPixels,
      input,
    );
  }

  /// 모서리 좌표 > 원본 화면 안의 영역
  static PixelRegion _clip(
    double left,
    double top,
    double right,
    double bottom,
    FootRegionInput input,
  ) {
    final int clippedLeft = left.floor().clamp(0, input.sourceWidth);
    final int clippedTop = top.floor().clamp(0, input.sourceHeight);
    return PixelRegion(
      left: clippedLeft,
      top: clippedTop,
      width: right.floor().clamp(0, input.sourceWidth) - clippedLeft,
      height: bottom.floor().clamp(0, input.sourceHeight) - clippedTop,
    );
  }
}
