import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';

final analysisAccuracyModeProvider =
    NotifierProvider<AnalysisAccuracyModeNotifier, AnalysisAccuracyMode>(
      AnalysisAccuracyModeNotifier.new,
    );

/// 설정 분석 방식 상태: 기본 빠르게 > 저장값 불러오기, 바꾸면 바로 저장
class AnalysisAccuracyModeNotifier extends Notifier<AnalysisAccuracyMode> {
  // preferences.json: 분석 방식 (AnalysisAccuracyMode 이름, quickest 가장 빠르게 / fast 빠르게 / best 가장 정확하게)
  static const String analysisAccuracyModePreferenceKey =
      'analysisAccuracyMode';

  // 저장값 없음·모르는 값일 때
  static const AnalysisAccuracyMode defaultMode = AnalysisAccuracyMode.fast;

  // 로그 접두사
  static const String _logTag = 'analysis accuracy mode';

  // 불러오기 전에 사용자가 바꾼 값은 저장값으로 덮지 않음
  bool _hasUserChanged = false;

  @override
  AnalysisAccuracyMode build() {
    _loadSavedPreference();
    return defaultMode;
  }

  /// 저장된 이름 > 분석 방식 (없거나 모르는 이름이면 기본값)
  static AnalysisAccuracyMode fromPreferenceValue(String? preferenceValue) {
    for (final AnalysisAccuracyMode mode in AnalysisAccuracyMode.values) {
      if (mode.name == preferenceValue) return mode;
    }
    return defaultMode;
  }

  Future<void> _loadSavedPreference() async {
    try {
      final String? savedModeName = await ref
          .read(appPreferenceStoreProvider)
          .readString(analysisAccuracyModePreferenceKey);
      if (savedModeName == null || _hasUserChanged || !ref.mounted) return;
      state = fromPreferenceValue(savedModeName);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'load failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  /// 분석 방식 변경: 화면 먼저 반영 > 저장 (저장 실패는 기록만)
  Future<void> selectMode(AnalysisAccuracyMode mode) async {
    _hasUserChanged = true;
    state = mode;
    AppLogger.info(_logTag, 'changed : ${mode.name}');
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeString(analysisAccuracyModePreferenceKey, mode.name);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }
}
