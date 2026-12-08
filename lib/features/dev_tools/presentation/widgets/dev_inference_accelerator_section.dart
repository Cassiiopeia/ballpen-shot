import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/domain/inference_accelerator.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_inference_accelerator_provider.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_text_block.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_toggle_row.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_section.dart';

/// 추론 실행 장치 고르기: 이 플랫폼에서 고를 수 있는 장치마다 줄 1개, 고른 장치만 켬 > 마지막 분석 장치·시간 (#320)
class DevInferenceAcceleratorSection extends ConsumerWidget {
  const DevInferenceAcceleratorSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final InferenceAccelerator selectedAccelerator = ref.watch(
      devInferenceAcceleratorProvider,
    );
    return DevToolsSection(
      title: '추론 실행 장치',
      children: <Widget>[
        for (final InferenceAccelerator accelerator
            in InferenceAccelerator.availableFor(
              isIos: defaultTargetPlatform == TargetPlatform.iOS,
            ))
          DevToggleRow(
            label: accelerator.label,
            isOn: accelerator == selectedAccelerator,
            onChanged: (_) => ref
                .read(devInferenceAcceleratorProvider.notifier)
                .select(accelerator),
          ),
        DevTextBlock(
          text: describeLastAnalysisInference(),
          emptyText: '아직 분석한 영상이 없어요',
        ),
      ],
    );
  }
}
