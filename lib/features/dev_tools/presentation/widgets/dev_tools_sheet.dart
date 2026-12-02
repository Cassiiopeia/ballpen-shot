import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_analysis_tab.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_diagnostics_tab.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_e2e_tab.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_situation_tab.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 개발자 도구 탭 4개: 진단, 분석, E2E, 상황 흉내
enum DevToolsTab {
  diagnostics('진단'),
  analysis('분석'),
  e2e('E2E'),
  situation('상황');

  const DevToolsTab(this.label);

  final String label;
}

/// 개발자 도구 시트 내용: 위 세그먼트로 탭 전환 > 탭별 묶음 (본문만 스크롤)
class DevToolsSheet extends StatefulWidget {
  const DevToolsSheet({super.key, required this.navigatorKey});

  final GlobalKey<NavigatorState> navigatorKey;

  @override
  State<DevToolsSheet> createState() => _DevToolsSheetState();
}

class _DevToolsSheetState extends State<DevToolsSheet> {
  // 시트 본문 최대 높이 (화면 높이 대비)
  static const double _bodyMaxHeightFraction = 0.6;

  DevToolsTab _selectedTab = DevToolsTab.diagnostics;

  @override
  Widget build(BuildContext context) {
    final double bodyMaxHeight =
        MediaQuery.sizeOf(context).height * _bodyMaxHeightFraction;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsSegmentedControl<DevToolsTab>(
          options: <BsSegmentOption<DevToolsTab>>[
            for (final DevToolsTab tab in DevToolsTab.values)
              BsSegmentOption<DevToolsTab>(label: tab.label, value: tab),
          ],
          selectedValue: _selectedTab,
          onChanged: (DevToolsTab tab) => setState(() => _selectedTab = tab),
        ),
        const SizedBox(height: BsSpacing.lg),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: bodyMaxHeight),
          child: SingleChildScrollView(child: _buildBody()),
        ),
      ],
    );
  }

  Widget _buildBody() => switch (_selectedTab) {
    DevToolsTab.diagnostics => const DevDiagnosticsTab(),
    DevToolsTab.analysis => const DevAnalysisTab(),
    DevToolsTab.e2e => DevE2eTab(navigatorKey: widget.navigatorKey),
    DevToolsTab.situation => const DevSituationTab(),
  };
}
