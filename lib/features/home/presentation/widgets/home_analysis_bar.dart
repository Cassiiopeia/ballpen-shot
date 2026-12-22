import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_queue_bar.dart';
import 'package:ballpen_shot/features/device_tuning/presentation/widgets/device_tuning_pill.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';

/// 홈 하단 분석 줄: 다시 측정 안내 + 분석 대기열 줄 (시작 화면·보관함 공용)
class HomeAnalysisBar extends StatelessWidget {
  const HomeAnalysisBar({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // 업데이트 뒤 다시 측정하는 동안의 조용한 한 줄
        const DeviceTuningPill(
          style: BsSurfaceStyle.floatingBar,
          padding: EdgeInsets.only(bottom: BsSpacing.md),
        ),
        AnalysisQueueBar(onPressed: onPressed),
      ],
    );
  }
}
