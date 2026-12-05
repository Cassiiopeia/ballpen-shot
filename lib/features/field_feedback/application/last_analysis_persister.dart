import 'dart:async';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';
import 'package:ballpen_shot/features/field_feedback/data/last_analysis_file_store.dart';

/// 최근 분석 요약 파일 저장 (테스트 빌드 전용): 몇 초마다 최근 분석이 바뀌었으면 요약(프레임 읽기 지표 포함)을 덮어씀, 백그라운드 전환 때 즉시
/// 분석 중 프로세스가 갑자기 죽어도 다음 실행 피드백에 직전 분석 지표가 남게 함
class LastAnalysisPersister {
  LastAnalysisPersister({
    required LastAnalysisFileStore store,
    required FieldDebugSession? Function() readLatestSession,
    DateTime Function() readNow = DateTime.now,
  }) : _store = store,
       _readLatestSession = readLatestSession,
       _readNow = readNow;

  // 저장 확인 간격
  static const Duration flushInterval = Duration(seconds: 5);
  static const String _logTag = 'last analysis file';

  final LastAnalysisFileStore _store;
  final FieldDebugSession? Function() _readLatestSession;
  final DateTime Function() _readNow;
  Timer? _timer;
  // 마지막 저장의 세션 id·경과 ms·끝 (같으면 다시 쓰지 않음)
  String? _savedSignature;
  bool _isWriting = false;

  void start() => _timer ??= Timer.periodic(flushInterval, (_) => flushNow());

  /// 최근 분석이 마지막 저장 뒤 바뀌었으면 저장 (쓰는 중이면 건너뜀, 실패는 로그만)
  Future<void> flushNow() async {
    final FieldDebugSession? session = _readLatestSession();
    if (session == null || _isWriting) return;
    final String signature =
        '${session.localSessionId}:${session.elapsedMilliseconds}:${session.outcome}';
    if (signature == _savedSignature) return;
    _isWriting = true;
    try {
      await _store.writeCurrent(
        session.toLastAnalysisJson(savedAt: _readNow()),
      );
      _savedSignature = signature;
    } catch (error) {
      AppLogger.warning(_logTag, 'save failed', error: error);
    } finally {
      _isWriting = false;
    }
  }
}
