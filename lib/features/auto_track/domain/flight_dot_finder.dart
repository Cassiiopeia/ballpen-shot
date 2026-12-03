import 'dart:math' as math;
import 'dart:typed_data';

import 'flight_dot_settings.dart';
import 'gray_frame.dart';
import 'region_frame.dart';

/// 응답 지도의 봉우리 하나 (현재 프레임 좌표 px, 부호 응답)
typedef ResponsePeak = ({int x, int y, double response});

/// 응답 지도 > 후보 봉우리, 정지 물체 판정용 저장 응답, 후보 색(갈색 정도)
abstract final class FlightDotFinder {
  /// 안쪽 영역(지면 경계 위)의 국소 최대(반경 안 최대), 최소 응답 이상 봉우리 (프레임 좌표)
  /// response는 computed 영역 크기, 국소 최대 비교는 computed 안·지면 경계 위만
  static List<ResponsePeak> findPeaks(
    Float32List response,
    PixelRegion computed,
    PixelRegion core,
    int groundLimitRow,
  ) {
    final List<ResponsePeak> peaks = <ResponsePeak>[];
    final int rowEnd =
        math.min(core.top + core.height, groundLimitRow) - computed.top;
    final int rowLimit = math.min(
      computed.height,
      groundLimitRow - computed.top,
    );
    for (int row = core.top - computed.top; row < rowEnd; row++) {
      for (
        int column = core.left - computed.left;
        column < core.left - computed.left + core.width;
        column++
      ) {
        final double magnitude = response[row * computed.width + column].abs();
        if (magnitude < FlightDotSettings.candidateMinimumResponse ||
            !_isLocalMaximum(response, computed.width, rowLimit, column, row)) {
          continue;
        }
        peaks.add((
          x: column + computed.left,
          y: row + computed.top,
          response: response[row * computed.width + column],
        ));
      }
    }
    return peaks;
  }

  /// 응답 크기 순 상위 (프레임당 후보 수 상한)
  static List<ResponsePeak> keepStrongest(List<ResponsePeak> peaks) {
    peaks.sort(
      (ResponsePeak first, ResponsePeak second) =>
          second.response.abs().compareTo(first.response.abs()),
    );
    return peaks.take(FlightDotSettings.candidatesPerFrame).toList();
  }

  /// 응답 > 정수 1바이트 (배율 곱, 범위 밖은 끝값)
  static Int8List storeResponse(Float32List response) {
    final Int8List stored = Int8List(response.length);
    for (int index = 0; index < response.length; index++) {
      stored[index] = (response[index] * FlightDotSettings.storedResponseScale)
          .round()
          .clamp(-127, 127);
    }
    return stored;
  }

  /// 정지 물체 단서: 저장 응답(area 크기)의 (x, y) 반경 안에 같은 부호 응답이 비율 x |응답| 이상
  static bool hasSameSignResponse(
    Int8List stored,
    PixelRegion area,
    double x,
    double y,
    double response,
  ) {
    const int radius = FlightDotSettings.staticRadius;
    final int centerX = x.round() - area.left, centerY = y.round() - area.top;
    final double needed =
        FlightDotSettings.staticResponseRatio *
        response.abs() *
        FlightDotSettings.storedResponseScale;
    final int sign = response > 0 ? 1 : -1;
    for (
      int row = math.max(0, centerY - radius);
      row <= math.min(area.height - 1, centerY + radius);
      row++
    ) {
      for (
        int column = math.max(0, centerX - radius);
        column <= math.min(area.width - 1, centerX + radius);
        column++
      ) {
        if (stored[row * area.width + column] * sign >= needed) return true;
      }
    }
    return false;
  }

  /// 갈색 정도: (점 - 둘레 고리) 색 차이의 (dR - dB) / (|dR|+|dG|+|dB|)
  /// 평면이 밝기(RGB 최댓값)·파랑뿐이라 dR ~ 밝기 차, dG ~ 둘의 평균으로 근사 (흙·디봇 > 0.3, 흰·어두운 공 ~0)
  static double measureBrownness(
    GrayFrame brightness,
    GrayFrame blue,
    double x,
    double y,
  ) {
    const int outer = FlightDotSettings.colorRingOuter;
    final int centerX = x.round(), centerY = y.round();
    if (centerX < outer ||
        centerY < outer ||
        centerX >= brightness.width - outer ||
        centerY >= brightness.height - outer) {
      return 0;
    }
    final double brightnessDifference = _centerMinusRing(
      brightness,
      centerX,
      centerY,
    );
    final double blueDifference = _centerMinusRing(blue, centerX, centerY);
    final double greenDifference = (brightnessDifference + blueDifference) / 2;
    return (brightnessDifference - blueDifference) /
        (brightnessDifference.abs() +
            greenDifference.abs() +
            blueDifference.abs() +
            1e-3);
  }

  static double _centerMinusRing(GrayFrame plane, int centerX, int centerY) {
    const int outer = FlightDotSettings.colorRingOuter;
    double centerSum = 0, ringSum = 0;
    int centerCount = 0, ringCount = 0;
    for (int dy = -outer; dy <= outer; dy++) {
      for (int dx = -outer; dx <= outer; dx++) {
        final double distance = math.sqrt(dx * dx + dy * dy);
        final int level =
            plane.pixels[(centerY + dy) * plane.width + centerX + dx];
        if (distance <= FlightDotSettings.colorCenterRadius) {
          centerSum += level;
          centerCount++;
        } else if (distance >= FlightDotSettings.colorRingInner &&
            distance <= outer) {
          ringSum += level;
          ringCount++;
        }
      }
    }
    return centerSum / centerCount - ringSum / ringCount;
  }

  /// (column, row)의 크기가 반경 안 모든 화소 크기 이상
  static bool _isLocalMaximum(
    Float32List response,
    int width,
    int rowLimit,
    int column,
    int row,
  ) {
    const int radius = FlightDotSettings.nonMaximumRadius;
    final double magnitude = response[row * width + column].abs();
    for (
      int otherRow = math.max(0, row - radius);
      otherRow <= math.min(rowLimit - 1, row + radius);
      otherRow++
    ) {
      for (
        int otherColumn = math.max(0, column - radius);
        otherColumn <= math.min(width - 1, column + radius);
        otherColumn++
      ) {
        if (response[otherRow * width + otherColumn].abs() > magnitude) {
          return false;
        }
      }
    }
    return true;
  }
}
