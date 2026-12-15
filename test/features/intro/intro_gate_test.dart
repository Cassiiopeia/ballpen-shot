import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/intro/application/intro_gate_notifier.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';

import '../../support/table_test_runner.dart';

/// 새 사용자 컨테이너: 빈 설정 저장소 + 빈 보관함 (저장소는 확인용으로 함께 돌려줌)
({ProviderContainer container, AppPreferenceStore store}) _newUser({
  Map<String, String> savedStrings = const <String, String>{},
}) {
  final MemoryAppPreferenceStore store = MemoryAppPreferenceStore();
  final ProviderContainer container = ProviderContainer(
    overrides: [
      appPreferenceStoreProvider.overrideWithValue(store),
      shotRepositoryProvider.overrideWithValue(MemoryShotRepository()),
      isShotLibrarySupportedProvider.overrideWithValue(true),
    ],
  );
  addTearDown(container.dispose);
  for (final MapEntry<String, String> entry in savedStrings.entries) {
    store.writeString(entry.key, entry.value);
  }
  return (container: container, store: store);
}

void main() {
  testRows('첫 실행 소개: 한 번만, 건너뛰면 설정 그대로, 답은 보통 설정에 저장, 기존 사용자는 안 봄', {
    '새 사용자는 소개를 보고 끝내면 다시 안 보임': () async {
      final user = _newUser();
      expect(
        await user.container.read(introGateProvider.future),
        IntroGate.show,
      );
      await user.container.read(introGateProvider.notifier).finish();
      expect(
        await user.store.readBool(IntroGateNotifier.hasFinishedPreferenceKey),
        isTrue,
      );
      // 다음 실행: 새 컨테이너가 같은 저장소를 읽음
      final nextRun = ProviderContainer(
        overrides: [
          appPreferenceStoreProvider.overrideWithValue(user.store),
          shotRepositoryProvider.overrideWithValue(MemoryShotRepository()),
          isShotLibrarySupportedProvider.overrideWithValue(true),
        ],
      );
      addTearDown(nextRun.dispose);
      expect(await nextRun.read(introGateProvider.future), IntroGate.hide);
    },
    '건너뛰면 두 설정은 기본값 그대로 저장되지 않음': () async {
      final user = _newUser();
      await user.container.read(introGateProvider.future);
      await user.container.read(introGateProvider.notifier).finish();
      expect(
        await user.store.readString(
          DistanceUnitNotifier.distanceUnitPreferenceKey,
        ),
        isNull,
      );
      expect(
        await user.store.readString(
          AnalysisMethodSelectionNotifier.analysisAccuracyModePreferenceKey,
        ),
        isNull,
      );
      expect(user.container.read(distanceUnitProvider), DistanceUnit.meter);
      expect(
        user.container.read(analysisAccuracyModeProvider),
        AnalysisAccuracyMode.fast,
      );
    },
    '답은 거리 단위·분석 방식 설정 키에 바로 저장': () async {
      final user = _newUser();
      await user.container
          .read(distanceUnitProvider.notifier)
          .selectUnit(DistanceUnit.yard);
      await user.container
          .read(analysisMethodSelectionProvider.notifier)
          .selectMode(AnalysisAccuracyMode.best);
      expect(
        await user.store.readString(
          DistanceUnitNotifier.distanceUnitPreferenceKey,
        ),
        'yard',
      );
      expect(
        await user.store.readString(
          AnalysisMethodSelectionNotifier.analysisAccuracyModePreferenceKey,
        ),
        'best',
      );
    },
    '기존 사용자(저장된 설정)는 소개 없이 조용히 끝냄 처리': () async {
      final user = _newUser(
        savedStrings: <String, String>{
          DistanceUnitNotifier.distanceUnitPreferenceKey: 'yard',
        },
      );
      expect(
        await user.container.read(introGateProvider.future),
        IntroGate.hide,
      );
      expect(
        await user.store.readBool(IntroGateNotifier.hasFinishedPreferenceKey),
        isTrue,
      );
    },
  });
}
