import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/data/onnx_ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';

import '../../support/table_test_runner.dart';

/// 저장값(없으면 null)을 넣은 컨테이너 > 저장값 불러오기까지 기다림
Future<ProviderContainer> _createLoadedContainer({
  String? savedModeName,
  bool isAutoTrackSupported = true,
}) async {
  final MemoryAppPreferenceStore preferenceStore = MemoryAppPreferenceStore();
  if (savedModeName != null) {
    await preferenceStore.writeString(
      AnalysisAccuracyModeNotifier.analysisAccuracyModePreferenceKey,
      savedModeName,
    );
  }
  final ProviderContainer container = ProviderContainer(
    overrides: [
      appPreferenceStoreProvider.overrideWithValue(preferenceStore),
      // 웹 흉내: 자동 감지 불가 환경
      isAutoTrackSupportedProvider.overrideWithValue(isAutoTrackSupported),
    ],
  );
  addTearDown(container.dispose);
  container.read(analysisAccuracyModeProvider);
  await Future<void>.delayed(Duration.zero);
  return container;
}

void main() {
  // 설정 분석 방식 3단계: 저장값 하위 호환, 기본값, 학습 모델 사용 단일 판정
  testRows('분석 방식: 저장값 읽기·기본값·학습 모델 사용 판정', {
    '저장값 3종이 그대로 읽힘': () async {
      for (final AnalysisAccuracyMode mode in AnalysisAccuracyMode.values) {
        final ProviderContainer container = await _createLoadedContainer(
          savedModeName: mode.name,
        );
        expect(container.read(analysisAccuracyModeProvider), mode);
      }
    },
    '저장값 없음·모르는 이름 > 기본 빠르게': () async {
      expect(
        AnalysisAccuracyModeNotifier.defaultMode,
        AnalysisAccuracyMode.fast,
      );
      for (final String? savedModeName in <String?>[null, 'unknownMode']) {
        final ProviderContainer container = await _createLoadedContainer(
          savedModeName: savedModeName,
        );
        expect(
          container.read(analysisAccuracyModeProvider),
          AnalysisAccuracyMode.fast,
        );
      }
    },
    '웹에서는 가장 정확하게여도 규칙 분석': () async {
      final ProviderContainer container = await _createLoadedContainer(
        savedModeName: AnalysisAccuracyMode.best.name,
        isAutoTrackSupported: false,
      );
      expect(container.read(isBallModelEnabledProvider), isFalse);
      expect(container.read(autoTrackServiceProvider).ballModelRuntime, isNull);
    },
    '가장 빠르게 > 학습 모델 실행기 없음, 빠르게로 바꾸면 실행기 붙음': () async {
      final ProviderContainer container = await _createLoadedContainer(
        savedModeName: AnalysisAccuracyMode.quickest.name,
      );
      expect(container.read(isBallModelEnabledProvider), isFalse);
      expect(container.read(autoTrackServiceProvider).ballModelRuntime, isNull);
      await container
          .read(analysisAccuracyModeProvider.notifier)
          .selectMode(AnalysisAccuracyMode.fast);
      expect(
        container.read(autoTrackServiceProvider).ballModelRuntime,
        same(OnnxBallModelRuntime.shared),
      );
    },
  });
}
