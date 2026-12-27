import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';

final analysisSpeedRecordProvider =
    NotifierProvider<AnalysisSpeedRecordNotifier, Map<String, List<double>>>(
      AnalysisSpeedRecordNotifier.new,
    );

/// 이 기기 분석 속도 기록: 방식(resultKey)별 영상 1초당 분석 초, 최근 몇 건 > preferences.json
/// 기록 지점 2개: 분석 대기열 작업 끝, 편집 화면 안 분석 끝 (실패·취소, 타구를 못 찾은 분석은 기록 안 함)
class AnalysisSpeedRecordNotifier extends Notifier<Map<String, List<double>>> {
  // preferences.json: 방식별 기록 JSON ({"model-wholeVideo-twentySeconds": [35.1, 33.8]})
  // 옛 이름 'analysisSpeedRecords' 는 일찍 끝난 분석이 섞여 읽지 않음
  static const String speedRecordPreferenceKey =
      'completedAnalysisSpeedRecords';

  // 로그 접두사
  static const String _logTag = 'analysis speed record';

  @override
  Map<String, List<double>> build() {
    _loadSavedRecords();
    return const <String, List<double>>{};
  }

  /// 방식 하나의 기록 (없으면 빈 목록)
  List<double> recordsOf(AnalysisMethodSettings methodSettings) =>
      state[methodSettings.resultKey] ?? const <double>[];

  Future<void> _loadSavedRecords() async {
    try {
      final String? savedJson = await ref
          .read(appPreferenceStoreProvider)
          .readString(speedRecordPreferenceKey);
      if (savedJson == null || !ref.mounted) return;
      final Map<String, List<double>> loaded = _fromJson(savedJson);
      state = <String, List<double>>{...loaded, ...state};
    } catch (error) {
      _logFailure('load', error);
    }
  }

  static Map<String, List<double>> _fromJson(String savedJson) {
    final Object? decoded = jsonDecode(savedJson);
    if (decoded is! Map<String, Object?>) return const <String, List<double>>{};
    return <String, List<double>>{
      for (final MapEntry<String, Object?> entry in decoded.entries)
        if (entry.value case final List<Object?> values)
          entry.key: <double>[
            for (final Object? savedRatio in values)
              if (savedRatio is num && savedRatio > 0) savedRatio.toDouble(),
          ],
    };
  }

  /// 전체 지움 (추론 장치가 바뀌면 이전 장치로 잰 시간은 예상에 쓰지 않음)
  Future<void> clear() async {
    state = const <String, List<double>>{};
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeString(speedRecordPreferenceKey, jsonEncode(state));
    } catch (error) {
      _logFailure('clear', error);
    }
  }

  /// 끝난 분석 > 영상 1초당 분석 초 (타구를 못 찾아 일찍 끝났거나 영상 길이·총 시간 모르면 null)
  static double? toRecordableRatio(AutoTrackResult autoTrackResult) {
    if (autoTrackResult.confirmedShots.isEmpty) return null;
    return AnalysisDurationEstimator.toSecondsPerVideoSecond(
      // 멈춰 기다린 시간은 속도가 아니므로 뺌
      analysisMilliseconds:
          (autoTrackResult.stageMilliseconds['total'] ?? 0) -
          (autoTrackResult.stageMilliseconds['paused'] ?? 0),
      videoDurationSeconds: autoTrackResult.videoDurationSeconds,
    );
  }

  /// 끝난 분석 1건 기록: 실제 경로 키(실행기 없으면 규칙) > 비율 추가 > 저장 (기록할 수 없는 분석은 건너뜀)
  Future<void> recordFinishedAnalysis(
    AutoTrackService service,
    AutoTrackResult autoTrackResult,
  ) async {
    final double? ratio = toRecordableRatio(autoTrackResult);
    if (ratio == null) return;
    final String methodKey = service.effectiveMethodSettings.resultKey;
    state = <String, List<double>>{
      ...state,
      methodKey: AnalysisDurationEstimator.appendRecord(
        state[methodKey] ?? const <double>[],
        ratio,
      ),
    };
    AppLogger.info(
      _logTag,
      'recorded : $methodKey ${ratio.toStringAsFixed(2)}s per video second',
    );
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeString(speedRecordPreferenceKey, jsonEncode(state));
    } catch (error) {
      _logFailure('save', error);
    }
  }

  void _logFailure(String action, Object error) {
    AppLogger.warning(
      _logTag,
      '$action failed : reason=${FailureReasonClassifier.classify(error).name}',
      error: error,
    );
  }
}
