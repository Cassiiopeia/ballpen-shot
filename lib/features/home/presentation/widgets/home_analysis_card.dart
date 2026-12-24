import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_progress_card.dart';
import 'package:ballpen_shot/features/device_tuning/presentation/widgets/device_tuning_pill.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';

/// 홈 분석 자리: 다시 측정 안내 + 분석 카드 (시작 화면·보관함 공용)
class HomeAnalysisCard extends StatelessWidget {
  const HomeAnalysisCard({
    super.key,
    required this.buildThumbnail,
    required this.onPressed,
    required this.onRetryPressed,
  });

  final Widget Function(AnalysisJob job) buildThumbnail;
  final Future<void> Function() onPressed;
  final ValueChanged<AnalysisJob> onRetryPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 업데이트 뒤 다시 측정하는 동안의 조용한 한 줄
        const DeviceTuningPill(
          style: BsSurfaceStyle.floatingBar,
          padding: EdgeInsets.only(bottom: BsSpacing.md),
        ),
        AnalysisProgressCard(
          buildThumbnail: buildThumbnail,
          onPressed: onPressed,
          onRetryPressed: onRetryPressed,
        ),
      ],
    );
  }
}
