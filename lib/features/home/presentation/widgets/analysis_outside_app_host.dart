import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_session.dart';
import 'package:ballpen_shot/features/home/application/analysis_notification_prompt.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/analysis_notification_prompt_sheet.dart';

/// 앱 밖 분석 연결 (#152): 앱 상태 변화를 이어 가기 세션에 전달, 긴 분석 시작 때 알림 권한 시트 한 번
/// 홈 화면 아래에 두어 편집 화면 위에서도 시트가 뜸 (루트 Navigator)
class AnalysisOutsideAppHost extends ConsumerStatefulWidget {
  const AnalysisOutsideAppHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AnalysisOutsideAppHost> createState() =>
      _AnalysisOutsideAppHostState();
}

class _AnalysisOutsideAppHostState
    extends ConsumerState<AnalysisOutsideAppHost> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onStateChange: (AppLifecycleState state) {
        ref
            .read(analysisContinuationSessionProvider)
            .handleAppLifecycleState(state);
        // 꺼 두지 않고 날짜를 넘긴 경우: 앞으로 올 때 남은 분석 수 갱신
        if (state == AppLifecycleState.resumed) {
          ref.read(dailyAnalysisCountProvider.notifier).refresh();
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 앱이 켜져 있는 동안 세션 유지
    ref.watch(analysisContinuationSessionProvider);
    ref.listen<AnalysisNotificationPromptState>(
      analysisNotificationPromptProvider,
      (_, AnalysisNotificationPromptState promptState) {
        if (promptState != AnalysisNotificationPromptState.requested) return;
        ref.read(analysisNotificationPromptProvider.notifier).markShown();
        unawaited(AnalysisNotificationPromptSheet.show(context, ref));
      },
    );
    return widget.child;
  }
}
