import 'dart:math' as math;
import 'dart:ui';

/// 공중 경로 평활: 점 > 곡률 부호가 한 번도 안 바뀌는 매끈한 점 (S자 혹 제거)
/// 평활 세기를 올려 가며 처음 부호 변화가 없어지는 세기를 고르고, 허용 오차 밖 점은 이상치로 낮춰 다시 맞춤
abstract final class AirPathSmoother {
  // 관측 점 통과 허용 오차 (정규화 좌표): 1080x1920 영상에서 가로 10.8px, 세로 19.2px
  // 이보다 벗어난 점은 이상치로 보고 모양 맞춤에서 비중을 낮춤
  static const double maximumPointDeviation = 0.01;
  // 점 하나라도 이만큼 넘게 벗어나거나 끝점이 허용 오차를 넘으면 한 방향 곡선이 관측을 못 따르는 경로라 평활하지 않고 그대로 둠
  static const double _maximumOutlierDeviation = 0.04;
  // 안쪽 점 중 이상치 비율이 이 값을 넘으면 한 방향 곡선으로 설명되지 않는 경로라 평활하지 않고 그대로 둠
  static const double _maximumOutlierFraction = 0.5;
  // 곡률 부호 판정: 곡선을 이 간격(정규화 길이, 1080px 영상 8px)으로 다시 찍어 이웃 방향 차이를 봄
  // 방향 차이가 이 각(라디안) 아래면 직선으로 보고 부호 판정에서 뺌
  static const double _signProbeSpacing = 0.0075;
  static const double _minimumSignificantTurnRadians = 0.004;
  // 시작점(발사 위치)·끝점 고정 비중, 이상치 비중, 이상치 재맞춤 횟수
  static const double _launchPointWeight = 10000;
  static const double _endPointWeight = 25;
  static const double _outlierWeight = 0.02;
  static const int _outlierRefitRounds = 3;
  // 평활 세기 사다리: 처음 값에서 배수씩 올림 (끝 세기는 사실상 직선)
  static const double _firstSmoothness = 0.01;
  static const double _smoothnessStep = 4;
  static const int _smoothnessRungCount = 22;

  /// 점(시간순) > 같은 개수의 평활된 점 (점이 4개 미만이거나 이미 한 방향이면 그대로)
  /// toCurveSamples: 점을 지나는 실제 곡선의 촘촘한 표본 (부호 변화는 이 곡선으로 판정)
  static List<Offset> smooth(
    List<Offset> positions,
    List<Offset> Function(List<Offset> candidate) toCurveSamples,
  ) {
    if (positions.length < 4 ||
        countCurvatureSignChanges(toCurveSamples(positions)) == 0) {
      return positions;
    }
    final List<double> spans = _toSpans(positions);
    final List<double> weights = List<double>.filled(positions.length, 1);
    weights[0] = _launchPointWeight;
    weights[positions.length - 1] = _endPointWeight;
    List<Offset> smoothed = _smoothUntilOneDirection(
      positions,
      spans,
      weights,
      toCurveSamples,
    );
    for (int round = 0; round < _outlierRefitRounds; round++) {
      bool isWeightChanged = false;
      for (int index = 1; index < positions.length - 1; index++) {
        final double weight =
            (smoothed[index] - positions[index]).distance >
                maximumPointDeviation
            ? _outlierWeight
            : 1;
        if (weight != weights[index]) {
          weights[index] = weight;
          isWeightChanged = true;
        }
      }
      if (!isWeightChanged) break;
      smoothed = _smoothUntilOneDirection(
        positions,
        spans,
        weights,
        toCurveSamples,
      );
    }
    return _isFaithfulToPoints(positions, smoothed) ? smoothed : positions;
  }

  /// 점(시간순) > 같은 개수의 점: heldIndexes 점은 그 자리, 나머지만 한 방향이 되는 만큼 최소로 옮김 (#645)
  /// 손으로 끈 점은 이상치로 낮추거나 버리지 않음
  static List<Offset> smoothHolding(
    List<Offset> positions,
    Set<int> heldIndexes,
    List<Offset> Function(List<Offset> candidate) toCurveSamples,
  ) {
    if (positions.length < 4 ||
        countCurvatureSignChanges(toCurveSamples(positions)) == 0) {
      return positions;
    }
    return _smoothUntilOneDirection(
      positions,
      _toSpans(positions),
      List<double>.filled(positions.length, 1),
      toCurveSamples,
      heldIndexes: heldIndexes,
    );
  }

  /// 평활 결과가 관측을 충분히 따르는지 (끝점은 허용 오차 안, 한 점도 크게 벗어나지 않음, 이상치는 안쪽 점의 절반 이하)
  static bool _isFaithfulToPoints(
    List<Offset> positions,
    List<Offset> smoothed,
  ) {
    final int lastIndex = positions.length - 1;
    int outlierCount = 0;
    for (int index = 0; index <= lastIndex; index++) {
      final double deviation = (smoothed[index] - positions[index]).distance;
      final bool isEndPoint = index == 0 || index == lastIndex;
      if (deviation > _maximumOutlierDeviation ||
          (isEndPoint && deviation > maximumPointDeviation)) {
        return false;
      }
      if (!isEndPoint && deviation > maximumPointDeviation) outlierCount++;
    }
    return outlierCount <= (positions.length - 2) * _maximumOutlierFraction;
  }

  /// 이웃 점 사이 거리 (0 나눗셈 방지 하한)
  static List<double> _toSpans(List<Offset> positions) => <double>[
    for (int index = 1; index < positions.length; index++)
      math.max(1e-6, (positions[index] - positions[index - 1]).distance),
  ];

  /// 곡선 표본 > 곡률 부호 변화 횟수 (일정 간격으로 다시 찍은 점의 방향 차이 부호, 작은 차이는 건너뜀)
  static int countCurvatureSignChanges(List<Offset> curveSamples) {
    final List<Offset> probes = <Offset>[curveSamples.first];
    for (final Offset sample in curveSamples) {
      if ((sample - probes.last).distance >= _signProbeSpacing) {
        probes.add(sample);
      }
    }
    int changeCount = 0;
    int previousSign = 0;
    for (int index = 1; index < probes.length - 1; index++) {
      final Offset before = probes[index] - probes[index - 1];
      final Offset after = probes[index + 1] - probes[index];
      final double turn = math.atan2(
        before.dx * after.dy - before.dy * after.dx,
        before.dx * after.dx + before.dy * after.dy,
      );
      if (turn.abs() < _minimumSignificantTurnRadians) continue;
      final int sign = turn > 0 ? 1 : -1;
      if (previousSign != 0 && sign != previousSign) changeCount++;
      previousSign = sign;
    }
    return changeCount;
  }

  /// 부호 변화가 없어지는 가장 약한 평활 (끝 세기까지 안 되면 가장 센 평활)
  static List<Offset> _smoothUntilOneDirection(
    List<Offset> positions,
    List<double> spans,
    List<double> weights,
    List<Offset> Function(List<Offset> candidate) toCurveSamples, {
    Set<int> heldIndexes = const <int>{},
  }) {
    List<Offset> smoothed = positions;
    double smoothness = _firstSmoothness;
    for (int rung = 0; rung < _smoothnessRungCount; rung++) {
      smoothed = _solve(positions, spans, weights, smoothness, heldIndexes);
      if (countCurvatureSignChanges(toCurveSamples(smoothed)) == 0) {
        return smoothed;
      }
      smoothness *= _smoothnessStep;
    }
    return smoothed;
  }

  /// 가중 최소제곱: sum w|Q-P|^2 + smoothness * sum |이차 차분(Q)|^2 (간격이 다른 점 기준)
  static List<Offset> _solve(
    List<Offset> positions,
    List<double> spans,
    List<double> weights,
    double smoothness,
    Set<int> heldIndexes,
  ) {
    final int count = positions.length;
    final double meanSpan = spans.reduce((a, b) => a + b) / spans.length;
    final double rowScale = meanSpan * meanSpan;
    final List<List<double>> matrix = <List<double>>[
      for (int row = 0; row < count; row++) List<double>.filled(count + 2, 0),
    ];
    for (int row = 0; row < count; row++) {
      matrix[row][row] += weights[row];
      matrix[row][count] = weights[row] * positions[row].dx;
      matrix[row][count + 1] = weights[row] * positions[row].dy;
    }
    for (int middle = 1; middle < count - 1; middle++) {
      final double before = spans[middle - 1];
      final double after = spans[middle];
      final List<int> columns = <int>[middle - 1, middle, middle + 1];
      final List<double> coefficients = <double>[
        2 / (before * (before + after)) * rowScale,
        -2 / (before * after) * rowScale,
        2 / (after * (before + after)) * rowScale,
      ];
      for (int first = 0; first < 3; first++) {
        for (int second = 0; second < 3; second++) {
          matrix[columns[first]][columns[second]] +=
              smoothness * coefficients[first] * coefficients[second];
        }
      }
    }
    // 고정 점: 그 행을 Q = P 로 바꿔 평활 세기와 무관하게 제자리
    for (final int row in heldIndexes) {
      matrix[row].fillRange(0, count, 0);
      matrix[row][row] = 1;
      matrix[row][count] = positions[row].dx;
      matrix[row][count + 1] = positions[row].dy;
    }
    _eliminate(matrix, count);
    return <Offset>[
      for (int row = 0; row < count; row++)
        Offset(matrix[row][count], matrix[row][count + 1]),
    ];
  }

  /// 가우스 소거 (부분 피벗): 오른쪽 두 열이 해
  static void _eliminate(List<List<double>> matrix, int count) {
    for (int column = 0; column < count; column++) {
      int pivot = column;
      for (int row = column + 1; row < count; row++) {
        if (matrix[row][column].abs() > matrix[pivot][column].abs()) {
          pivot = row;
        }
      }
      final List<double> swapped = matrix[column];
      matrix[column] = matrix[pivot];
      matrix[pivot] = swapped;
      for (int row = 0; row < count; row++) {
        if (row == column) continue;
        final double factor = matrix[row][column] / matrix[column][column];
        if (factor == 0) continue;
        for (int target = column; target < count + 2; target++) {
          matrix[row][target] -= factor * matrix[column][target];
        }
      }
    }
    for (int row = 0; row < count; row++) {
      final double diagonal = matrix[row][row];
      matrix[row][count] /= diagonal;
      matrix[row][count + 1] /= diagonal;
    }
  }
}
