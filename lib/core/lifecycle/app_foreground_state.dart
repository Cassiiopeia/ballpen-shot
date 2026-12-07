import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 앱 생명주기 > 앞 화면 여부 (상태 모름은 앞 화면으로 봄, inactive·hidden·paused 는 뒤)
bool isAppLifecycleResumed() {
  final AppLifecycleState? lifecycleState =
      SchedulerBinding.instance.lifecycleState;
  return lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
}

/// 진단용 앱 상태: 앞 화면 여부 + 생명주기 이름 (resumed·inactive·hidden·paused·detached, 모르면 unknown)
typedef AppLifecycleSnapshot = ({bool isForeground, String stateName});

AppLifecycleSnapshot readAppLifecycleSnapshot() {
  try {
    return (
      isForeground: isAppLifecycleResumed(),
      stateName: SchedulerBinding.instance.lifecycleState?.name ?? 'unknown',
    );
  } on FlutterError {
    // 바인딩 준비 전 (순수 Dart 시험): 상태 모름
    return (isForeground: true, stateName: 'unknown');
  }
}

/// 지금 앱이 앞 화면인지 읽기 (시험은 고정값으로 교체)
final isAppInForegroundProvider = Provider<bool Function()>(
  (Ref ref) => isAppLifecycleResumed,
);
