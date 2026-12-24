import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 보관함을 읽는 동안 영상 개수나 진행량을 추정하지 않는 대기 장면
class ShotLibrarySkeleton extends StatelessWidget {
  const ShotLibrarySkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: AppLocalizations.of(context).libraryLoading,
    child: const SafeArea(child: TrajectoryLoading()),
  );
}
