import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_path.dart';

/// 끝을 착지까지 당긴 경로 (#648): 꼭대기까지는 그대로, 내려오는 구간을 꼭대기 기준으로 늘이거나 줄임
/// 꼭대기 접선이 가로라 꺾이지 않고, 착지 위치에 연속이라 끄는 동안 모양이 튀지 않음
class TrajectoryPulledPath implements TrajectoryPath {
  TrajectoryPulledPath({
    required this.basePath,
    required this.apexParameter,
    required this.endParameter,
    required Offset landing,
  }) : _apex = basePath.positionAt(apexParameter),
       _end = basePath.positionAt(endParameter),
       _endShift = landing - basePath.positionAt(endParameter);

  final TrajectoryPath basePath;

  /// 당기기 시작하는 자리 (endParameter 보다 작음)
  final double apexParameter;
  final double endParameter;

  final Offset _apex;
  final Offset _end;
  final Offset _endShift;

  // 내려오는 폭이 이 아래면 늘이기 비율이 터지므로 선 길이 비율로 당김 (화면 비율, 사이는 섞음)
  static const double _shortestScaledSpan = 0.02;
  static const double _fullyScaledSpan = 0.1;

  @override
  Offset positionAt(double parameter) {
    final Offset position = basePath.positionAt(parameter);
    if (parameter <= apexParameter) return position;
    final double ratio =
        ((parameter - apexParameter) / (endParameter - apexParameter)).clamp(
          0.0,
          1.0,
        );
    final double lengthWeight = ratio * ratio * (3 - 2 * ratio);
    return position +
        Offset(
          _endShift.dx *
              _toWeight(
                position.dx - _apex.dx,
                _end.dx - _apex.dx,
                lengthWeight,
              ),
          _endShift.dy *
              _toWeight(
                position.dy - _apex.dy,
                _end.dy - _apex.dy,
                lengthWeight,
              ),
        );
  }

  // 내려온 비율만큼 당김 (= 꼭대기 기준 늘이기), 폭이 좁으면 선 길이 비율
  double _toWeight(double travelled, double span, double lengthWeight) {
    final double scaledShare =
        ((span.abs() - _shortestScaledSpan) /
                (_fullyScaledSpan - _shortestScaledSpan))
            .clamp(0.0, 1.0);
    if (scaledShare == 0) return lengthWeight;
    return lengthWeight +
        ((travelled / span).clamp(0.0, 1.0) - lengthWeight) * scaledShare;
  }
}
