import 'dart:ui';

import 'package:flutter/foundation.dart';

/// 장면 변환 3x3 (행 우선, 정규화 좌표 0..1): 기준 프레임 좌표 > 그 시각 프레임 좌표
/// 자동 감지의 화소 단위 PlaneTransform을 영상 크기로 나눈 값 (해상도와 무관하게 저장·표시)
@immutable
class SceneTransform {
  const SceneTransform(this.matrix);

  static const SceneTransform identity = SceneTransform(<double>[
    1,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    1,
  ]);

  // 저장 자릿수: 소수 6자리 (정규화 1e-6 = 1920px 영상에서 0.002px)
  static const int _storedFractionDigits = 6;
  static const int _storedValueCount = 8;

  final List<double> matrix;

  Offset apply(Offset position) {
    final double w =
        matrix[6] * position.dx + matrix[7] * position.dy + matrix[8];
    return Offset(
      (matrix[0] * position.dx + matrix[1] * position.dy + matrix[2]) / w,
      (matrix[3] * position.dx + matrix[4] * position.dy + matrix[5]) / w,
    );
  }

  SceneTransform get inverted {
    final List<double> m = matrix;
    final double a = m[4] * m[8] - m[5] * m[7];
    final double b = m[5] * m[6] - m[3] * m[8];
    final double c = m[3] * m[7] - m[4] * m[6];
    final double determinant = m[0] * a + m[1] * b + m[2] * c;
    return SceneTransform(<double>[
      a / determinant,
      (m[2] * m[7] - m[1] * m[8]) / determinant,
      (m[1] * m[5] - m[2] * m[4]) / determinant,
      b / determinant,
      (m[0] * m[8] - m[2] * m[6]) / determinant,
      (m[2] * m[3] - m[0] * m[5]) / determinant,
      c / determinant,
      (m[1] * m[6] - m[0] * m[7]) / determinant,
      (m[0] * m[4] - m[1] * m[3]) / determinant,
    ]);
  }

  /// 두 변환 사이 (원소별 보간, 마지막 원소 1로 맞춘 뒤): 이웃 표본 사이 시각용
  static SceneTransform lerp(SceneTransform from, SceneTransform to, double t) {
    final List<double> a = from._normalized, b = to._normalized;
    return SceneTransform(<double>[
      for (int index = 0; index < 9; index++)
        a[index] + (b[index] - a[index]) * t,
    ]);
  }

  List<double> get _normalized => <double>[
    for (final double value in matrix) value / matrix[8],
  ];

  /// 저장 형식: 마지막 원소를 1로 맞춘 앞 8개 (소수 6자리)
  List<double> toJson() => <double>[
    for (final double value in _normalized.take(_storedValueCount))
      double.parse(value.toStringAsFixed(_storedFractionDigits)),
  ];

  /// 저장 형식 > 변환 (숫자 8개가 아니거나 유한하지 않으면 null)
  static SceneTransform? fromJson(Object? json) {
    if (json is! List || json.length != _storedValueCount) return null;
    final List<double> matrixEntries = <double>[];
    for (final Object? value in json) {
      if (value is! num || !value.isFinite) return null;
      matrixEntries.add(value.toDouble());
    }
    return SceneTransform(<double>[...matrixEntries, 1]);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SceneTransform && listEquals(other.matrix, matrix);

  @override
  int get hashCode => Object.hashAll(matrix);
}
