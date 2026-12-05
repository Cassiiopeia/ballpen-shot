import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/file_app_preference_store.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';

/// 분석 중 표식 저장소: {앱 지원 폴더}/analysis_marker/preferences.json, 웹은 메모리 (시험에서는 메모리로 교체)
/// 설정 파일과 따로 둬 설정값 쓰기와 겹치지 않음
final analyzingShotMarkerStoreProvider = Provider<AppPreferenceStore>((
  Ref ref,
) {
  if (kIsWeb) return MemoryAppPreferenceStore();
  return FileAppPreferenceStore(
    resolveDirectory: AnalyzingShotMarker.resolveMarkerDirectory,
  );
});

/// 앱이 켜져 있는 동안 유지: 대기열의 분석 중 샷이 바뀔 때마다 표식 갱신
final analyzingShotMarkerProvider = Provider<AnalyzingShotMarker>((Ref ref) {
  final AnalyzingShotMarker marker = AnalyzingShotMarker(
    ref.read(analyzingShotMarkerStoreProvider),
  );
  ref.listen<String?>(
    analysisQueueProvider.select(AnalyzingShotMarker.findAnalyzingShotId),
    (_, String? shotId) => marker.recordAnalyzingShotId(shotId),
    fireImmediately: true,
  );
  return marker;
});

/// 분석 중 표식 (#203): 샷 분석이 시작되면 샷 id 기록, 끝·실패·취소·멈춤으로 분석 중 샷이 없어지면 지움
/// 다음 실행에서 표식이 남아 있으면 직전 프로세스가 그 샷을 분석하던 중에 꺼진 것 (iOS·Android 공통)
class AnalyzingShotMarker {
  AnalyzingShotMarker(this._store) {
    _previousAnalyzingShotId = _readStoredShotId();
    // 쓰기는 직전 실행 값을 읽은 뒤부터 (덮어쓰기 전에 읽음)
    _lastWrite = _previousAnalyzingShotId.then((_) {});
  }

  // analysis_marker/preferences.json: 분석 중인 샷 id (빈 문자열은 분석 중 아님), ios ProcessExitChannel.swift 가 실행 시작 때 같은 파일·키를 읽음
  static const String analyzingShotIdPreferenceKey = 'analyzingShotId';
  // 앱 지원 폴더 안 표식 폴더 이름
  static const String markerDirectoryName = 'analysis_marker';
  static const String _noShotId = '';
  // 로그 접두사
  static const String _logTag = 'analysis marker';

  final AppPreferenceStore _store;
  late final Future<String?> _previousAnalyzingShotId;
  late Future<void> _lastWrite;
  // 마지막으로 쓰기를 요청한 값 (같은 값 반복 쓰기 방지, 처음에는 쓴 적 없음)
  String? _requestedShotId;
  bool _hasRequestedWrite = false;

  /// 직전 실행이 남긴 분석 중 샷 id (없으면 null, 이번 실행의 기록과 무관)
  Future<String?> readPreviousAnalyzingShotId() => _previousAnalyzingShotId;

  /// 분석 중 샷 바뀜 > 표식 쓰기 (같은 값이면 건너뜀, 요청 순서대로 씀)
  void recordAnalyzingShotId(String? shotId) {
    if (_hasRequestedWrite && _requestedShotId == shotId) return;
    _hasRequestedWrite = true;
    _requestedShotId = shotId;
    _lastWrite = _lastWrite.then((_) => _writeShotId(shotId));
  }

  /// 대기열 > 분석 중인 샷 id (샷 없는 작업·분석 중 없음은 null)
  static String? findAnalyzingShotId(List<AnalysisJob> jobs) => jobs
      .where((AnalysisJob job) => job.status == AnalysisJobStatus.analyzing)
      .firstOrNull
      ?.shotId;

  /// 표식 폴더: {앱 지원 폴더}/analysis_marker (없으면 만듦)
  static Future<Directory> resolveMarkerDirectory() async {
    final Directory supportDirectory = await getApplicationSupportDirectory();
    return Directory(
      '${supportDirectory.path}/$markerDirectoryName',
    ).create(recursive: true);
  }

  /// 저장된 표식 읽기 (없음·빈 값·읽기 실패는 null)
  Future<String?> _readStoredShotId() async {
    try {
      final String? storedShotId = await _store.readString(
        analyzingShotIdPreferenceKey,
      );
      return storedShotId == null || storedShotId == _noShotId
          ? null
          : storedShotId;
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'read failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      return null;
    }
  }

  /// 표식 쓰기 (실패는 기록만)
  Future<void> _writeShotId(String? shotId) async {
    try {
      await _store.writeString(
        analyzingShotIdPreferenceKey,
        shotId ?? _noShotId,
      );
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'write failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }
}
