import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/app_update/application/app_update_controller.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_section.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';

/// 새 버전 안내 흉내: 도구를 닫으면 홈에 안내 화면
class DevAppUpdateSection extends ConsumerWidget {
  const DevAppUpdateSection({super.key});

  // 버튼 이름 > 띄울 상태
  static const Map<String, ({bool isRequired, AppUpdatePhase phase})>
  _previews = <String, ({bool isRequired, AppUpdatePhase phase})>{
    '새 버전 안내': (isRequired: false, phase: AppUpdatePhase.offered),
    '필수 업데이트': (isRequired: true, phase: AppUpdatePhase.offered),
    '받는 중': (isRequired: false, phase: AppUpdatePhase.downloading),
    '다 받음': (isRequired: false, phase: AppUpdatePhase.downloaded),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DevToolsSection(
      title: '업데이트 안내',
      children: <Widget>[
        for (final MapEntry(:key, :value) in _previews.entries)
          BsPillButton(
            label: key,
            onPressed: () => ref
                .read(appUpdateProvider.notifier)
                .preview(isRequired: value.isRequired, phase: value.phase),
          ),
      ],
    );
  }
}
