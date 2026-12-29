import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_section.dart';
import 'package:ballpen_shot/features/review/application/review_prompt_coordinator.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';

/// 별점 시험: 기록 지우기, 조건과 무관하게 창 요청
class DevReviewSection extends ConsumerWidget {
  const DevReviewSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReviewPromptCoordinator coordinator = ref.read(
      reviewPromptCoordinatorProvider,
    );
    return DevToolsSection(
      title: '별점',
      children: <Widget>[
        BsPillButton(
          label: '별점 기록 지우기',
          isExpanded: true,
          onPressed: () => unawaited(coordinator.reset()),
        ),
        BsPillButton(
          label: '별점 창 바로 요청',
          isExpanded: true,
          onPressed: () => unawaited(coordinator.requestNow()),
        ),
      ],
    );
  }
}
