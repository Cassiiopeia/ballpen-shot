import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/point_navigation.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 점 번호 '4/8' (손잡이 있는 점 기준), 아래 줄에 역할 (처음·정점·끝, 그 외는 빈 줄)
/// 번호는 옆 버튼 글자와 세로 가운데: 역할 줄만큼의 빈 줄을 위에도 둠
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
    final AppLocalizations texts = AppLocalizations.of(context);
    final String? role = switch (PointNavigation.toRole(points, pointIndex)) {
      PointRole.start => texts.editorPointStart,
      PointRole.apex => texts.editorPointApex,
      PointRole.end => texts.editorPointEnd,
      null => null,
    };
    // 역할이 없는 점도 같은 높이 (라벨 높이가 점마다 들쭉날쭉하지 않게)
    final Widget roleLine = Text(
      role ?? ' ',
      maxLines: 1,
      style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
    );
    // 좁은 화면·큰 글자에서는 남는 폭에 맞춰 줄임
    // 위아래 여백: 역할 글자('끝' 받침)가 판 아래 끝에 붙어 잘려 보이지 않게
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: BsSpacing.xs),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // 번호를 가운데로 맞추는 자리 (보이지 않고 읽히지 않음)
            Visibility(
              visible: false,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: roleLine,
            ),
            Text(
              '${handleIndexes.indexOf(pointIndex) + 1}/${handleIndexes.length}',
              style: BsTypography.label,
            ),
            roleLine,
          ],
        ),
      ),
    );
  }
}
