import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_ads_section.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_app_update_section.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_review_section.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_toggle_row.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_section.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 상황 흉내 탭: 처음 실행, 샷 저장 실패, 분석 실패, 느린 기기
/// 값은 메모리에만 있어 앱을 다시 켜면 해제, 켜져 있으면 가장자리 손잡이 아이콘이 빨강
class DevSituationTab extends ConsumerWidget {
  const DevSituationTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DevSimulation simulation = ref.watch(devSimulationProvider);
    void update(DevSimulation Function(DevSimulation current) change) =>
        ref.read(devSimulationProvider.notifier).update(change);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const DevAdsSection(),
        const DevAppUpdateSection(),
        const DevReviewSection(),
        _buildSimulation(simulation, update),
      ],
    );
  }

  Widget _buildSimulation(
    DevSimulation simulation,
    void Function(DevSimulation Function(DevSimulation current) change) update,
  ) {
    return DevToolsSection(
      title: '상황 흉내',
      children: <Widget>[
        DevToggleRow(
          label: '처음 실행 상태 (보관함 비어 보임)',
          isOn: simulation.isFirstRunSimulated,
          onChanged: (bool isOn) => update(
            (DevSimulation current) =>
                current.copyWith(isFirstRunSimulated: isOn),
          ),
        ),
        DevToggleRow(
          label: '보관함 많음 (있는 샷을 60칸까지 복제)',
          isOn: simulation.isLargeLibrarySimulated,
          onChanged: (bool isOn) => update(
            (DevSimulation current) =>
                current.copyWith(isLargeLibrarySimulated: isOn),
          ),
        ),
        DevToggleRow(
          label: '샷 저장 실패',
          isOn: simulation.isSaveFailureSimulated,
          onChanged: (bool isOn) => update(
            (DevSimulation current) =>
                current.copyWith(isSaveFailureSimulated: isOn),
          ),
        ),
        DevToggleRow(
          label: '분석 실패',
          isOn: simulation.isAnalysisFailureSimulated,
          onChanged: (bool isOn) => update(
            (DevSimulation current) =>
                current.copyWith(isAnalysisFailureSimulated: isOn),
          ),
        ),
        DevToggleRow(
          label: '느린 기기 (분석 시작 8초 지연)',
          isOn: simulation.isSlowAnalysisSimulated,
          onChanged: (bool isOn) => update(
            (DevSimulation current) =>
                current.copyWith(isSlowAnalysisSimulated: isOn),
          ),
        ),
        Text(
          '앱을 다시 켜면 모두 꺼져요',
          style: BsTypography.label.copyWith(color: BsColors.textSecondary),
        ),
      ],
    );
  }
}
