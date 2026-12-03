import 'dart:math' as math;
import 'dart:typed_data';

import 'foot_roi_settings.dart';
import 'gray_frame.dart';
import 'sample_statistics.dart';

/// 작은 원형 자리의 밝기 대비: 상자 백분위, 덩어리와 둘레의 차, 사방 고립
abstract final class SpotContrast {
  static double boxPercentile(
    Uint8List pixels,
    int width,
    int left,
    int top,
    int boxWidth,
    int boxHeight,
    double share,
  ) {
    final Float64List samples = Float64List(boxWidth * boxHeight);
    int count = 0;
    for (int row = top; row < top + boxHeight; row++) {
      for (int column = left; column < left + boxWidth; column++) {
        samples[count++] = pixels[row * width + column].toDouble();
      }
    }
    return SampleStatistics.percentileInPlace(samples, count, share);
  }

  /// (centerX, centerY) 반경 안에서 가장 밝은 지름 크기 덩어리 - 둘레 60 백분위. 화면 밖이면 null
  static double? blobStrength(
    GrayFrame plane,
    int centerX,
    int centerY,
    int diameter,
    int radius,
  ) {
    final int pad = radius + 2 * diameter + 2;
    if (centerX - pad < 0 ||
        centerY - pad < 0 ||
        centerX + pad >= plane.width ||
        centerY + pad >= plane.height) {
      return null;
    }
    final int coreHalf = math.max(3, (diameter * 0.7).round()) ~/ 2;
    final int coreArea = (2 * coreHalf + 1) * (2 * coreHalf + 1);
    int bestSum = -1, peakX = centerX, peakY = centerY;
    for (int y = centerY - radius; y <= centerY + radius; y++) {
      for (int x = centerX - radius; x <= centerX + radius; x++) {
        int sum = 0;
        for (int row = y - coreHalf; row <= y + coreHalf; row++) {
          final int start = row * plane.width;
          for (int column = x - coreHalf; column <= x + coreHalf; column++) {
            sum += plane.pixels[start + column];
          }
        }
        if (sum > bestSum) {
          bestSum = sum;
          peakX = x;
          peakY = y;
        }
      }
    }
    final double inner = diameter * 0.9 + 1, outer = diameter * 1.6 + 2;
    final Float64List ring = Float64List((2 * pad + 1) * (2 * pad + 1));
    int count = 0;
    for (int y = centerY - pad; y <= centerY + pad; y++) {
      for (int x = centerX - pad; x <= centerX + pad; x++) {
        final int squared =
            (x - peakX) * (x - peakX) + (y - peakY) * (y - peakY);
        if (squared >= inner * inner && squared <= outer * outer) {
          ring[count++] = plane.pixels[y * plane.width + x].toDouble();
        }
      }
    }
    if (count == 0) return null;
    return bestSum / coreArea -
        SampleStatistics.percentileInPlace(ring, count, 0.6);
  }

  /// 공은 사방이 바닥: 둘레 8칸 모두 중심보다 어두워야 함 (신발·옷 무늬는 한쪽이 같이 밝음)
  static bool isIsolated(
    GrayFrame plane,
    int centerX,
    int centerY,
    int diameter,
  ) {
    const int sectorCount = 8;
    final int outer = (1.5 * diameter).toInt();
    if (centerX - outer < 0 ||
        centerY - outer < 0 ||
        centerX + outer >= plane.width ||
        centerY + outer >= plane.height) {
      return false;
    }
    final List<double> core = <double>[];
    final List<double> ring = <double>[];
    final List<List<double>> sectors = <List<double>>[
      for (int sector = 0; sector < sectorCount; sector++) <double>[],
    ];
    for (int y = -outer; y <= outer; y++) {
      for (int x = -outer; x <= outer; x++) {
        final double distance = math.sqrt(x * x + y * y);
        final double brightness = plane
            .pixels[(centerY + y) * plane.width + centerX + x]
            .toDouble();
        if (distance <= diameter * 0.35) core.add(brightness);
        if (distance < diameter * 0.8 + 1 || distance > diameter * 1.35 + 2) {
          continue;
        }
        ring.add(brightness);
        final double turn = (math.atan2(y, x) + math.pi) / (2 * math.pi);
        sectors[(turn * sectorCount).toInt() % sectorCount].add(brightness);
      }
    }
    double percentile(List<double> samples, double share) =>
        SampleStatistics.percentileInPlace(
          Float64List.fromList(samples),
          samples.length,
          share,
        );
    final double center = percentile(core, 0.6);
    final double floor = math.max(
      FootRoiSettings.minimumIsolationDrop,
      (center - percentile(ring, 0.5)) * FootRoiSettings.isolationDropRatio,
    );
    return sectors.every(
      (List<double> sector) =>
          sector.isNotEmpty && center - percentile(sector, 0.5) > floor,
    );
  }
}
