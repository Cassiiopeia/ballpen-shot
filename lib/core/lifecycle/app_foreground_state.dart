import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 앱 생명주기 > 앞 화면 여부 (상태 모름은 앞 화면으로 봄, inactive·hidden·paused 는 뒤)
bool isAppLifecycleResumed() {
  final AppLifecycleState? lifecycleState =
      SchedulerBinding.instance.lifecycleState;
  return lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
}

/// 지금 앱이 앞 화면인지 읽기 (시험은 고정값으로 교체)
final isAppInForegroundProvider = Provider<bool Function()>(
  (Ref ref) => isAppLifecycleResumed,
);
