import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';

final analysisMethodSelectionProvider =
    NotifierProvider<AnalysisMethodSelectionNotifier, AnalysisMethodSelection>(
      AnalysisMethodSelectionNotifier.new,
    );

/// 실제 분석에 쓰는 3항목 값 (프리셋 또는 직접 설정)
final analysisMethodSettingsProvider = Provider<AnalysisMethodSettings>(
  (Ref ref) => ref.watch(analysisMethodSelectionProvider).effectiveSettings,
);

/// 대표 프리셋 (현장 피드백 서버 mode 3종): 직접 설정은 가장 가까운 프리셋
final analysisAccuracyModeProvider = Provider<AnalysisAccuracyMode>(
  (Ref ref) => ref.watch(analysisMethodSelectionProvider).representativeMode,
);

/// 분석 방식 선택 상태: 기본 빠르게 > 저장값 불러오기, 바꾸면 바로 저장
class AnalysisMethodSelectionNotifier
    extends Notifier<AnalysisMethodSelection> {
  // preferences.json: 분석 방식 (quickest 가장 빠르게 / fast 빠르게 / best 가장 정확하게 / custom 직접 설정)
  static const String analysisAccuracyModePreferenceKey =
      'analysisAccuracyMode';
  static const String customModePreferenceValue = 'custom';
  // preferences.json: 직접 설정 3항목 (각 enum 이름)
  static const String customSearchMethodPreferenceKey =
      'analysisCustomSearchMethod';
  static const String customSearchRangePreferenceKey =
      'analysisCustomSearchRange';
  static const String customRestBallCheckPreferenceKey =
      'analysisCustomRestBallCheck';

  // 저장값 없음·모르는 값일 때
  static const AnalysisAccuracyMode defaultMode = AnalysisAccuracyMode.fast;

  // 로그 접두사
  static const String _logTag = 'analysis accuracy mode';

  // 불러오기 전에 사용자가 바꾼 값은 저장값으로 덮지 않음
  bool _hasUserChanged = false;
  // 직접 설정을 저장한 적 없으면 처음 고를 때 지금 프리셋 값에서 시작
  bool _hasSavedCustomSettings = false;

  @override
  AnalysisMethodSelection build() {
    _loadSavedPreference();
    return AnalysisMethodSelection(
      presetMode: defaultMode,
      customSettings: AnalysisMethodSettings.fromPreset(defaultMode),
    );
  }

  /// 저장된 이름 > 프리셋 (직접 설정이면 null, 없거나 모르는 이름이면 기본값)
  static AnalysisAccuracyMode? fromPreferenceValue(String? preferenceValue) {
    if (preferenceValue == customModePreferenceValue) return null;
    for (final AnalysisAccuracyMode mode in AnalysisAccuracyMode.values) {
      if (mode.name == preferenceValue) return mode;
    }
    return defaultMode;
  }

  Future<void> _loadSavedPreference() async {
    try {
      final AppPreferenceStore store = ref.read(appPreferenceStoreProvider);
      final String? savedModeName = await store.readString(
        analysisAccuracyModePreferenceKey,
      );
      final AnalysisMethodSettings? savedCustomSettings =
          await _readCustomSettings(store);
      if (_hasUserChanged || !ref.mounted) return;
      _hasSavedCustomSettings = savedCustomSettings != null;
      state = AnalysisMethodSelection(
        presetMode: fromPreferenceValue(savedModeName),
        customSettings: savedCustomSettings ?? state.customSettings,
      );
    } catch (error) {
      _logFailure('load', error);
    }
  }

  /// 직접 설정 3항목 읽기 (하나라도 없거나 모르는 이름이면 null)
  static Future<AnalysisMethodSettings?> _readCustomSettings(
    AppPreferenceStore store,
  ) async {
    final BallSearchMethod? searchMethod = _byName(
      BallSearchMethod.values,
      await store.readString(customSearchMethodPreferenceKey),
    );
    final BallSearchRange? searchRange = _byName(
      BallSearchRange.values,
      await store.readString(customSearchRangePreferenceKey),
    );
    final RestBallCheckLength? restBallCheckLength = _byName(
      RestBallCheckLength.values,
      await store.readString(customRestBallCheckPreferenceKey),
    );
    if (searchMethod == null ||
        searchRange == null ||
        restBallCheckLength == null) {
      return null;
    }
    return AnalysisMethodSettings(
      searchMethod: searchMethod,
      searchRange: searchRange,
      restBallCheckLength: restBallCheckLength,
    );
  }

  static T? _byName<T extends Enum>(List<T> candidates, String? name) {
    for (final T candidate in candidates) {
      if (candidate.name == name) return candidate;
    }
    return null;
  }

  /// 프리셋 선택: 화면 먼저 반영 > 저장 (직접 설정 값은 그대로 둠)
  Future<void> selectMode(AnalysisAccuracyMode mode) async {
    _hasUserChanged = true;
    state = AnalysisMethodSelection(
      presetMode: mode,
      customSettings: state.customSettings,
    );
    AppLogger.info(_logTag, 'changed : ${mode.name}');
    await _save(<String, String>{analysisAccuracyModePreferenceKey: mode.name});
  }

  /// 직접 설정 선택: 저장한 적 없으면 지금 방식 값에서 시작
  Future<void> selectCustom() async {
    final AnalysisMethodSettings startSettings = _hasSavedCustomSettings
        ? state.customSettings
        : state.effectiveSettings;
    await updateCustomSettings(startSettings);
  }

  /// 직접 설정 3항목 변경 (직접 설정으로 전환 포함) > 저장
  Future<void> updateCustomSettings(AnalysisMethodSettings settings) async {
    _hasUserChanged = true;
    _hasSavedCustomSettings = true;
    state = AnalysisMethodSelection(presetMode: null, customSettings: settings);
    AppLogger.info(_logTag, 'changed : custom ${settings.resultKey}');
    await _save(<String, String>{
      analysisAccuracyModePreferenceKey: customModePreferenceValue,
      customSearchMethodPreferenceKey: settings.searchMethod.name,
      customSearchRangePreferenceKey: settings.searchRange.name,
      customRestBallCheckPreferenceKey: settings.restBallCheckLength.name,
    });
  }

  /// 저장 (실패는 기록만)
  Future<void> _save(Map<String, String> valueByKey) async {
    try {
      final AppPreferenceStore store = ref.read(appPreferenceStoreProvider);
      for (final MapEntry<String, String> entry in valueByKey.entries) {
        await store.writeString(entry.key, entry.value);
      }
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
