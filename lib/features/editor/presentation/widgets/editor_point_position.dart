import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/point_navigation.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 점 번호 '4/8' (손잡이 있는 점 기준), 아래 줄에 역할 (처음·정점·끝, 그 외는 빈 줄)
class EditorPointPosition extends StatelessWidget {
  const EditorPointPosition({
    super.key,
    required this.flight,
    required this.pointIndex,
  });

  final BallFlight flight;
  final int pointIndex;

  @override
  Widget build(BuildContext context) {
    final List<TrajectoryPoint> points = flight.points;
    if (pointIndex >= points.length) return const SizedBox.shrink();
    final List<int> handleIndexes = PointNavigation.toHandleIndexes(flight);
    final String? role = PointNavigation.toRoleLabel(points, pointIndex);
    // 좁은 화면·큰 글자에서는 남는 폭에 맞춰 줄임
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '${handleIndexes.indexOf(pointIndex) + 1}/${handleIndexes.length}',
            style: BsTypography.label,
          ),
          // 역할이 없는 점도 같은 높이 (라벨 높이가 점마다 들쭉날쭉하지 않게)
          Text(
            role ?? ' ',
            maxLines: 1,
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
