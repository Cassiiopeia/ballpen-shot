import 'dart:async';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/field_feedback/data/app_log_file_store.dart';

/// 앱 로그 파일 저장 (테스트 빌드 전용): 로그가 늘었을 때만 몇 초마다 링 버퍼를 파일로 덮어씀, 백그라운드 전환 때 즉시
/// 프로세스가 갑자기 죽어도 직전 로그가 남게 함 (바뀐 게 없으면 쓰지 않아 성능 영향 최소)
class AppLogPersister {
  AppLogPersister(this._store);

  // 저장 확인 간격
  static const Duration flushInterval = Duration(seconds: 3);
  static const String _logTag = 'app log file';

  final AppLogFileStore _store;
  Timer? _timer;
  int _savedRecordedCount = -1;
  bool _isWriting = false;

  void start() => _timer ??= Timer.periodic(flushInterval, (_) => flushNow());

  /// 마지막 저장 뒤 로그가 늘었으면 저장 (쓰는 중이면 건너뜀, 실패는 로그만)
  Future<void> flushNow() async {
    final int recordedCount = AppLogger.recordedCount;
    if (_isWriting || recordedCount == _savedRecordedCount) return;
    _isWriting = true;
    try {
      await _store.writeCurrent(AppLogger.recentLines());
      _savedRecordedCount = recordedCount;
    } catch (error) {
      AppLogger.warning(_logTag, 'save failed', error: error);
    } finally {
      _isWriting = false;
    }
  }
}
