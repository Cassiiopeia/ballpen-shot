import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';

/// 첫 실행 소개를 보여 줄지: show 보임, hide 안 보임
enum IntroGate { show, hide }

final introGateProvider = AsyncNotifierProvider<IntroGateNotifier, IntroGate>(
  IntroGateNotifier.new,
);

/// 첫 실행 소개 한 번만: 끝냄 표시 읽기 > 기존 사용자면 조용히 끝냄 처리 > 아니면 보임
/// 질문 답은 여기 저장하지 않음 (거리 단위·분석 방식 설정이 원본)
class IntroGateNotifier extends AsyncNotifier<IntroGate> {
  // preferences.json: 첫 실행 소개를 끝냈는지 (true 끝냄·건너뜀, 없음이면 아직)
  static const String hasFinishedPreferenceKey = 'hasFinishedIntro';
  static const String _logTag = 'intro';
  // preferences.json: 옛 편집 처음 안내 끝냄 (1.0 전 버전 사용자 판정용, 지금은 쓰지 않음)
  static const String _legacyEditorGuidePreferenceKey =
      'hasFinishedEditorGuide';

  @override
  Future<IntroGate> build() async {
    // 웹은 설정이 메모리뿐이라 매번 뜨지 않게 안 보임
    if (!ref.read(isShotLibrarySupportedProvider)) return IntroGate.hide;
    try {
      final AppPreferenceStore store = ref.read(appPreferenceStoreProvider);
      if (await store.readBool(hasFinishedPreferenceKey) ?? false) {
        return IntroGate.hide;
      }
      if (await _isExistingUser(store)) {
        await store.writeBool(hasFinishedPreferenceKey, isEnabled: true);
        AppLogger.info(_logTag, 'existing user : marked finished silently');
        return IntroGate.hide;
      }
      return IntroGate.show;
    } catch (error) {
      // 읽기 실패는 안 보임 (실패가 이어질 때 매번 뜨지 않게)
      _logFailure('load', error);
      return IntroGate.hide;
    }
  }

  /// 기존 사용자: 저장한 샷, 거리 단위, 분석 방식, 편집 안내 끝냄 중 하나라도 있음
  Future<bool> _isExistingUser(AppPreferenceStore store) async {
    final bool hasSavedPreference =
        await store.readString(
              DistanceUnitNotifier.distanceUnitPreferenceKey,
            ) !=
            null ||
        await store.readString(
              AnalysisMethodSelectionNotifier.analysisAccuracyModePreferenceKey,
            ) !=
            null ||
        await store.readBool(_legacyEditorGuidePreferenceKey) != null;
    if (hasSavedPreference) return true;
    final ShotLibraryState library = await ref.read(shotLibraryProvider.future);
    return library.shots.isNotEmpty;
  }

  /// 끝내기·건너뛰기: 화면 먼저 내림 > 저장 (저장 실패는 기록만, 다음 실행에 다시 보임)
  Future<void> finish() async {
    state = const AsyncData<IntroGate>(IntroGate.hide);
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeBool(hasFinishedPreferenceKey, isEnabled: true);
    } catch (error) {
      _logFailure('save', error);
    }
  }

  void _logFailure(String action, Object error) => AppLogger.warning(
    _logTag,
    '$action failed : reason=${FailureReasonClassifier.classify(error).name}',
    error: error,
  );
}
