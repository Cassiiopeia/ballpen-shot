import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/data/onnx_ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';

import '../../support/table_test_runner.dart';

/// 저장값(없으면 null)을 넣은 컨테이너 > 저장값 불러오기까지 기다림 (같은 저장소를 넘기면 다시 불러오기 흉내)
Future<ProviderContainer> _createLoadedContainer({
  String? savedModeName,
  bool isAutoTrackSupported = true,
  MemoryAppPreferenceStore? sharedPreferenceStore,
}) async {
  final MemoryAppPreferenceStore preferenceStore =
      sharedPreferenceStore ?? MemoryAppPreferenceStore();
  if (savedModeName != null) {
    await preferenceStore.writeString(
      AnalysisMethodSelectionNotifier.analysisAccuracyModePreferenceKey,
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
  container.read(analysisMethodSelectionProvider);
  container.read(analysisSpeedRecordProvider);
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
        AnalysisMethodSelectionNotifier.defaultMode,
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
          .read(analysisMethodSelectionProvider.notifier)
          .selectMode(AnalysisAccuracyMode.fast);
      expect(
        container.read(autoTrackServiceProvider).ballModelRuntime,
        same(OnnxBallModelRuntime.shared),
      );
    },
    '프리셋 3개 = 기존 분석 값 그대로 (규칙 / 타격음 주변 + 2초 / 영상 전체 + 20초)': () {
      expect(AnalysisMethodSettings.quickest.isBallModelUsed, isFalse);
      expect(AnalysisMethodSettings.fast.isWholeVideoSearched, isFalse);
      expect(
        AnalysisMethodSettings.fast.restBallCheckLength.seconds,
        BallModelSettings.fastPersistSeconds,
      );
      expect(AnalysisMethodSettings.best.isWholeVideoSearched, isTrue);
      expect(
        AnalysisMethodSettings.best.restBallCheckLength.seconds,
        BallModelSettings.persistSeconds,
      );
      for (final AnalysisAccuracyMode mode in AnalysisAccuracyMode.values) {
        final AnalysisMethodSettings settings =
            AnalysisMethodSettings.fromPreset(mode);
        expect(settings.matchingPreset, mode);
        expect(settings.closestPreset, mode);
      }
      // 기본 서비스 = 가장 정확하게 (기존 기본값)
      expect(
        const AutoTrackService().methodSettings,
        AnalysisMethodSettings.best,
      );
    },
    '결과 키 <-> 3항목 값 왕복, 모델 실행기가 없으면 실제 방식은 가장 빠르게 (#216)': () {
      for (final BallSearchRange searchRange in BallSearchRange.values) {
        for (final RestBallCheckLength restBallCheckLength
            in RestBallCheckLength.values) {
          final AnalysisMethodSettings settings = AnalysisMethodSettings.best
              .copyWith(
                searchRange: searchRange,
                restBallCheckLength: restBallCheckLength,
              );
          expect(
            AnalysisMethodSettings.fromResultKey(settings.resultKey),
            settings,
          );
        }
      }
      expect(
        AnalysisMethodSettings.fromResultKey('rules'),
        AnalysisMethodSettings.quickest,
      );
      expect(AnalysisMethodSettings.fromResultKey('unknown'), isNull);
      expect(
        const AutoTrackService().effectiveMethodSettings,
        AnalysisMethodSettings.quickest,
      );
    },
    '직접 설정: 지금 방식에서 시작 > 새 조합 저장 > 다시 열어도 유지, 서버 mode 는 가까운 프리셋': () async {
      final MemoryAppPreferenceStore preferenceStore =
          MemoryAppPreferenceStore();
      final ProviderContainer container = await _createLoadedContainer(
        savedModeName: AnalysisAccuracyMode.best.name,
        sharedPreferenceStore: preferenceStore,
      );
      final AnalysisMethodSelectionNotifier notifier = container.read(
        analysisMethodSelectionProvider.notifier,
      );
      await notifier.selectCustom();
      expect(
        container.read(analysisMethodSettingsProvider),
        AnalysisMethodSettings.best,
      );
      // 타격음 주변 + 20초: 프리셋에 없는 새 조합
      final AnalysisMethodSettings newCombination = AnalysisMethodSettings.best
          .copyWith(searchRange: BallSearchRange.aroundImpactSound);
      await notifier.updateCustomSettings(newCombination);
      expect(newCombination.matchingPreset, isNull);
      expect(
        container.read(analysisAccuracyModeProvider),
        AnalysisAccuracyMode.fast,
      );
      expect(
        container.read(autoTrackServiceProvider).methodSettings,
        newCombination,
      );
      // 프리셋으로 돌아갔다가 다시 열어도 직접 설정 값 유지
      await notifier.selectMode(AnalysisAccuracyMode.quickest);
      final ProviderContainer reopened = await _createLoadedContainer(
        sharedPreferenceStore: preferenceStore,
      );
      final AnalysisMethodSelection reloaded = reopened.read(
        analysisMethodSelectionProvider,
      );
      expect(reloaded.presetMode, AnalysisAccuracyMode.quickest);
      expect(reloaded.customSettings, newCombination);
      await reopened
          .read(analysisMethodSelectionProvider.notifier)
          .selectCustom();
      expect(reopened.read(analysisMethodSettingsProvider), newCombination);
    },
    '속도 기록: 끝난 분석 > 방식별 비율 저장 > 다시 열어도 예상 시간에 쓰임': () async {
      final MemoryAppPreferenceStore preferenceStore =
          MemoryAppPreferenceStore();
      final ProviderContainer container = await _createLoadedContainer(
        sharedPreferenceStore: preferenceStore,
      );
      // 20초 영상을 120초에 분석 > 영상 1초당 6초
      await container
          .read(analysisSpeedRecordProvider.notifier)
          .recordFinishedAnalysis(
            AutoTrackService(
              ballModelRuntime: OnnxBallModelRuntime.shared,
              methodSettings: AnalysisMethodSettings.fast,
            ),
            const AutoTrackResult(
              confirmedShots: <AutoTrackCandidate>[],
              possibleShots: <AutoTrackCandidate>[],
              framesPerSecond: 30,
              stageMilliseconds: <String, int>{'total': 120000},
              videoDurationSeconds: 20,
            ),
          );
      final ProviderContainer reopened = await _createLoadedContainer(
        sharedPreferenceStore: preferenceStore,
      );
      final List<double> records = reopened
          .read(analysisSpeedRecordProvider.notifier)
          .recordsOf(AnalysisMethodSettings.fast);
      expect(records, <double>[6]);
      expect(
        AnalysisDurationEstimator.estimate(
          methodSettings: AnalysisMethodSettings.fast,
          videoDurationSeconds: 30,
          recordedSecondsPerVideoSecond: records,
        ),
        (seconds: 180.0, isMeasuredOnDevice: true),
      );
    },
  });

  // 예상 시간 계산 (#215): 기록 평균 우선, 기록 전 #166 추정 비율, 근거 없으면 null
  testRows('분석 예상 시간: 영상 길이 x 영상 1초당 분석 초', {
    '기록 평균 x 영상 길이': () {
      expect(
        AnalysisDurationEstimator.estimate(
          methodSettings: AnalysisMethodSettings.best,
          videoDurationSeconds: 10,
          recordedSecondsPerVideoSecond: <double>[20, 40],
        ),
        (seconds: 300.0, isMeasuredOnDevice: true),
      );
    },
    '기록 전: 모델은 찾는 범위별 #166 추정, 규칙은 근거 없음, 영상 길이 모르면 없음': () {
      final AnalysisDurationEstimate? aroundSound =
          AnalysisDurationEstimator.estimate(
            methodSettings: AnalysisMethodSettings.fast,
            videoDurationSeconds: 23.6,
            recordedSecondsPerVideoSecond: const <double>[],
          );
      expect(aroundSound?.seconds, closeTo(146, 0.001));
      expect(aroundSound?.isMeasuredOnDevice, isFalse);
      expect(
        AnalysisDurationEstimator.estimate(
          methodSettings: AnalysisMethodSettings.best.copyWith(
            restBallCheckLength: RestBallCheckLength.twoSeconds,
          ),
          videoDurationSeconds: 23.6,
          recordedSecondsPerVideoSecond: const <double>[],
        )?.seconds,
        closeTo(832, 0.001),
      );
      for (final (AnalysisMethodSettings settings, double duration)
          in <(AnalysisMethodSettings, double)>[
            (AnalysisMethodSettings.quickest, 30),
            (AnalysisMethodSettings.fast, 0),
          ]) {
        expect(
          AnalysisDurationEstimator.estimate(
            methodSettings: settings,
            videoDurationSeconds: duration,
            recordedSecondsPerVideoSecond: const <double>[],
          ),
          isNull,
        );
      }
    },
    '기록은 최근 5건만, 0 이하 시간·길이는 기록 안 함': () {
      List<double> records = <double>[];
      for (int ratio = 1; ratio <= 7; ratio++) {
        records = AnalysisDurationEstimator.appendRecord(
          records,
          ratio.toDouble(),
        );
      }
      expect(records, <double>[3, 4, 5, 6, 7]);
      expect(
        AnalysisDurationEstimator.toSecondsPerVideoSecond(
          analysisMilliseconds: 0,
          videoDurationSeconds: 10,
        ),
        isNull,
      );
      expect(
        AnalysisDurationEstimator.toSecondsPerVideoSecond(
          analysisMilliseconds: 5000,
          videoDurationSeconds: 0,
        ),
        isNull,
      );
    },
  });
}
