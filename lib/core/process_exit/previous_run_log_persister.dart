import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_log_store.dart';

/// 지금 실행 로그를 파일로 저장 (#491): 로그가 늘었을 때만 몇 초마다, 앱이 가려질 때 바로
/// 갑자기 꺼져도 직전 실행 로그가 남아 다음 실행의 보고서에 쓰임
class PreviousRunLogPersister {
  PreviousRunLogPersister(this._store);

  // 저장 확인 간격
  static const Duration flushInterval = Duration(seconds: 3);
  static const String _logTag = 'previous run log';

  final PreviousRunLogStore _store;
  Timer? _timer;
  AppLifecycleListener? _lifecycleListener;
  int _savedRecordedCount = -1;
  bool _isWriting = false;

  /// 저장 시작 (앱 수명 동안 유지, 여러 번 불러도 한 번)
  void start() {
    _timer ??= Timer.periodic(flushInterval, (_) => unawaited(flushNow()));
    _lifecycleListener ??= AppLifecycleListener(
      onStateChange: (AppLifecycleState state) {
        // 가려지면 곧 종료될 수 있어 바로 저장
        if (state != AppLifecycleState.resumed) unawaited(flushNow());
      },
    );
  }

  /// 마지막 저장 뒤 로그가 늘었으면 저장 (쓰는 중이면 건너뜀, 실패는 로그만)
  Future<void> flushNow() async {
    final int recordedCount = AppLogger.recordedCount;
    if (_isWriting || recordedCount == _savedRecordedCount) return;
    _isWriting = true;
    try {
      await _store.writeCurrent(AppLogger.recentLines());
      _savedRecordedCount = recordedCount;
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    } finally {
      _isWriting = false;
    }
  }
}
