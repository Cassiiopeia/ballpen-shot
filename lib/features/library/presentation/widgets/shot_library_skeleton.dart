import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';

/// 보관함을 읽는 동안 영상 개수나 진행량을 추정하지 않는 대기 장면
class ShotLibrarySkeleton extends StatelessWidget {
  const ShotLibrarySkeleton({super.key});
  static const String loadingLabel = '보관함 읽는 중';

  @override
  Widget build(BuildContext context) => Semantics(
    label: loadingLabel,
    child: const SafeArea(child: TrajectoryLoading()),
  );
}
