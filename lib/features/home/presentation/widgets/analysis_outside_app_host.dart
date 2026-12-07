import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/application/analysis_continuation_session.dart';
import 'package:ballpen_shot/features/home/application/analysis_notification_prompt.dart';
import 'package:ballpen_shot/features/home/application/beta_open_notice_service.dart';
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
      onStateChange: (AppLifecycleState state) => ref
          .read(analysisContinuationSessionProvider)
          .handleAppLifecycleState(state),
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
        unawaited(_showNotificationPromptAfterBetaNotice());
      },
    );
    return widget.child;
  }

  /// 베타 오픈 공지가 확인·표시 중이면 닫힌 뒤 알림 권한 시트 (처음 안내끼리 겹침 방지)
  Future<void> _showNotificationPromptAfterBetaNotice() async {
    await ref.read(betaOpenNoticeServiceProvider).waitUntilClosed();
    if (!mounted) return;
    await AnalysisNotificationPromptSheet.show(context, ref);
  }
}
