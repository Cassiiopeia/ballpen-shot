import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_path.dart';

/// 두 곡선 사이 경로: 진행률 같은 자리를 weight 만큼 섞음 (곡선 종류가 바뀌는 구간의 튐 완화)
class TrajectoryBlendedPath implements TrajectoryPath {
  const TrajectoryBlendedPath({
    required this.from,
    required this.to,
    required this.weight,
  });

  /// 진행률 0..1 > 위치
  final Offset Function(double progress) from;
  final Offset Function(double progress) to;

  /// 0: from, 1: to
  final double weight;

  @override
  Offset positionAt(double parameter) =>
      Offset.lerp(from(parameter), to(parameter), weight)!;
}
