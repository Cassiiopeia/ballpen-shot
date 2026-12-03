import 'dart:math' as math;
import 'dart:typed_data';

import 'foot_roi_settings.dart';
import 'sample_statistics.dart';

/// 사라진 자리 검사: 임팩트 전·후 중앙값 조각(같은 중심의 정사각형)을 비교
/// 검사 3개: 둘레 지면이 그대로인지, 자리 중심이 둘레 지면 밝기로 수렴했는지, 둘레에서 어두운 것이 비켜나지 않았는지
abstract final class VacatedSpotChecks {
  /// 둘레 지면 상관 조각의 반폭 (px)
  static int groundHalf(int diameter) => (2.5 * diameter).toInt() + 6;

  /// 공 자리를 뺀 둘레를 부채꼴로 나눠 전후 상관, 가장 잘 맞는 칸들의 평균 (위치를 옮겨 본 최댓값)
  /// 디봇이 일부를 덮어도 남은 쪽으로 판단, 비킨 몸·신발은 전부 낮음
  /// before 한 변 2*half+1, after 한 변 2*(half+탐색 범위)+1
  static double groundCorrelation(
    Uint8List before,
    Uint8List after,
    int diameter,
  ) {
    final int half = groundHalf(diameter), side = 2 * half + 1;
    const int search = FootRoiSettings.groundSearchPixels;
    const int sectorCount = FootRoiSettings.groundSectorCount;
    final int afterSide = side + 2 * search;
    final List<List<int>> sectors = <List<int>>[
      for (int sector = 0; sector < sectorCount; sector++) <int>[],
    ];
    for (int y = -half; y <= half; y++) {
      for (int x = -half; x <= half; x++) {
        if (x * x + y * y < (diameter + 2) * (diameter + 2)) continue;
        final double turn = (math.atan2(y, x) + math.pi) / (2 * math.pi);
        sectors[(turn * sectorCount).toInt() % sectorCount].add(
          (y + half) * side + x + half,
        );
      }
    }
    final List<Float64List> centered = <Float64List>[];
    final List<double> norms = <double>[];
    for (final List<int> sector in sectors) {
      double sum = 0;
      for (final int index in sector) {
        sum += before[index];
      }
      final Float64List values = Float64List(sector.length);
      double squared = 0;
      for (int position = 0; position < sector.length; position++) {
        values[position] = before[sector[position]] - sum / sector.length;
        squared += values[position] * values[position];
      }
      centered.add(values);
      norms.add(math.sqrt(squared));
    }
    double best = -1;
    final Float64List scores = Float64List(sectorCount);
    for (int shiftY = 0; shiftY <= 2 * search; shiftY++) {
      for (int shiftX = 0; shiftX <= 2 * search; shiftX++) {
        for (int sector = 0; sector < sectorCount; sector++) {
          final List<int> indices = sectors[sector];
          double dot = 0, sum = 0, squared = 0;
          for (int position = 0; position < indices.length; position++) {
            final int index = indices[position];
            final int pixel =
                after[(index ~/ side + shiftY) * afterSide +
                    index % side +
                    shiftX];
            dot += centered[sector][position] * pixel;
            sum += pixel;
            squared += pixel * pixel;
          }
          final double variance = math.max(
            0,
            squared - sum * sum / indices.length,
          );
          scores[sector] = dot / (norms[sector] * math.sqrt(variance) + 1e-6);
        }
        scores.sort();
        double kept = 0;
        for (
          int sector = sectorCount - FootRoiSettings.groundSectorsKept;
          sector < sectorCount;
          sector++
        ) {
          kept += scores[sector];
        }
        best = math.max(best, kept / FootRoiSettings.groundSectorsKept);
      }
    }
    return best;
  }

  /// 비켜난 칸 수: 둘레 고리(지름 1~2배) 부채꼴 중 전에는 어두웠다가 뒤에 크게 밝아진 칸
  /// 두 조각 크기는 residualContrast 와 같음. 흙 튐은 어두워지는 쪽이라 세지 않음
  static int clearedSectorCount(
    Uint8List before,
    Uint8List after,
    int diameter,
  ) {
    final int outer = 2 * diameter, side = 2 * outer + 1;
    const int sectorCount = FootRoiSettings.groundSectorCount;
    final List<List<int>> sectors = <List<int>>[
      for (int sector = 0; sector < sectorCount; sector++) <int>[],
    ];
    for (int y = -outer; y <= outer; y++) {
      for (int x = -outer; x <= outer; x++) {
        final double distance = math.sqrt(x * x + y * y);
        if (distance < diameter || distance > outer) continue;
        final double turn = (math.atan2(y, x) + math.pi) / (2 * math.pi);
        sectors[(turn * sectorCount).toInt() % sectorCount].add(
          (y + outer) * side + x + outer,
        );
      }
    }
    double medianOf(Uint8List patch, List<int> indices) {
      final Float64List values = Float64List(indices.length);
      for (int position = 0; position < indices.length; position++) {
        values[position] = patch[indices[position]].toDouble();
      }
      return SampleStatistics.percentileInPlace(values, values.length, 0.5);
    }

    return sectors
        .where(
          (List<int> sector) =>
              medianOf(before, sector) <
              FootRoiSettings.clearedBrightnessRatio * medianOf(after, sector),
        )
        .length;
  }

  /// 남은 대비 비율: 0 수렴, 1 그대로. 그림자 경계처럼 둘레만 변하면 대비가 남음
  /// 두 조각 한 변 4*diameter+1 (둘레 고리 바깥 반지름 = 지름 2배)
  static double residualContrast(
    Uint8List before,
    Uint8List after,
    int diameter,
  ) {
    final int outer = 2 * diameter, side = 2 * outer + 1;
    double contrast(Uint8List patch) {
      final Float64List core = Float64List(side * side);
      final Float64List ring = Float64List(side * side);
      int coreCount = 0, ringCount = 0;
      for (int y = -outer; y <= outer; y++) {
        for (int x = -outer; x <= outer; x++) {
          final double distance = math.sqrt(x * x + y * y);
          final int pixel = patch[(y + outer) * side + x + outer];
          if (distance <= diameter * 0.4) core[coreCount++] = pixel.toDouble();
          if (distance >= diameter && distance <= outer) {
            ring[ringCount++] = pixel.toDouble();
          }
        }
      }
      return SampleStatistics.percentileInPlace(core, coreCount, 0.5) -
          SampleStatistics.percentileInPlace(ring, ringCount, 0.5);
    }

    return contrast(after) / math.max(contrast(before), 1);
  }
}
