import 'dart:async';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/features/auto_track/data/heatmap_accelerator_selection.dart';
import 'package:ballpen_shot/features/auto_track/data/inference_accelerator_run_marker.dart';
import 'package:ballpen_shot/features/auto_track/domain/inference_accelerator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

/// 앱 실행 1회 흉내: 같은 표식 저장소로 고른 장치(CoreML) 적용 > 분석 시작 (표식 읽기 끝)
Future<HeatmapAcceleratorSelection> _launchAndBeginAnalysis(
  AppPreferenceStore store,
) async {
  final HeatmapAcceleratorSelection selection = HeatmapAcceleratorSelection()
    ..applyChosenAccelerator(
      recommended: InferenceAccelerator.coreMl,
      marker: InferenceAcceleratorRunMarker(store),
    );
  await selection.beginAnalysis();
  return selection;
}

void main() {
  testRows('테스트 빌드 가속 기본값과 CPU 복귀 (#320)', <String, FutureOr<void> Function()>{
    '분석이 정상으로 끝나면 다음 실행도 권장 장치': () async {
      final AppPreferenceStore store = MemoryAppPreferenceStore();
      final HeatmapAcceleratorSelection first = await _launchAndBeginAnalysis(
        store,
      );
      expect(first.activeAccelerator, InferenceAccelerator.coreMl);
      await first.endAnalysis();
      final HeatmapAcceleratorSelection next = await _launchAndBeginAnalysis(
        store,
      );
      expect(next.activeAccelerator, InferenceAccelerator.coreMl);
    },
    '가속 분석 중 앱 종료 > 다음 실행부터 CPU, 개발자 도구에서 다시 고를 때까지 유지': () async {
      final AppPreferenceStore store = MemoryAppPreferenceStore();
      final HeatmapAcceleratorSelection crashed = await _launchAndBeginAnalysis(
        store,
      );
      expect(crashed.activeAccelerator, InferenceAccelerator.coreMl);
      // endAnalysis 없이 다음 실행 = 분석 중 프로세스 종료
      final HeatmapAcceleratorSelection afterCrash =
          await _launchAndBeginAnalysis(store);
      expect(afterCrash.activeAccelerator, InferenceAccelerator.cpu);
      await afterCrash.endAnalysis();
      final HeatmapAcceleratorSelection later = await _launchAndBeginAnalysis(
        store,
      );
      expect(later.activeAccelerator, InferenceAccelerator.cpu);
      await later.select(InferenceAccelerator.coreMl);
      final HeatmapAcceleratorSelection reselected =
          await _launchAndBeginAnalysis(store);
      expect(reselected.activeAccelerator, InferenceAccelerator.coreMl);
    },
    '백그라운드: CoreML 대신 CPU, 걸린 실패는 고장 아님, 뒤에서 앱이 꺼져도 다음 실행은 CoreML': () async {
      final AppPreferenceStore store = MemoryAppPreferenceStore();
      final HeatmapAcceleratorSelection selection =
          await _launchAndBeginAnalysis(store);
      final int departureCountAtStart = selection.backgroundDepartureCount;
      await selection.handleForegroundChanged(isForeground: false);
      expect(selection.runnableAccelerator, InferenceAccelerator.cpu);
      await selection.handleForegroundChanged(isForeground: true);
      // 돌아온 뒤에 도착한 실패도 추론 도중 벗어났으면 백그라운드 탓
      expect(
        selection.tryExcuseBackgroundFailure(
          InferenceAccelerator.coreMl,
          'gpu denied',
          departureCountAtStart: departureCountAtStart,
        ),
        isTrue,
      );
      expect(selection.runnableAccelerator, InferenceAccelerator.coreMl);
      await selection.handleForegroundChanged(isForeground: false);
      // endAnalysis 없이 다음 실행 = 뒤에서 프로세스 종료
      final HeatmapAcceleratorSelection next = await _launchAndBeginAnalysis(
        store,
      );
      expect(next.activeAccelerator, InferenceAccelerator.coreMl);
    },
    '가속 장치 실패는 첫 1회만 CPU 로 전환, 다시 고르면 그 장치': () async {
      final HeatmapAcceleratorSelection selection =
          await _launchAndBeginAnalysis(MemoryAppPreferenceStore());
      expect(
        selection.tryFallBackToCpu(InferenceAccelerator.coreMl, 'non-finite'),
        isTrue,
      );
      expect(
        selection.tryFallBackToCpu(InferenceAccelerator.coreMl, 'again'),
        isFalse,
      );
      expect(selection.activeAccelerator, InferenceAccelerator.cpu);
      await selection.select(InferenceAccelerator.xnnpack);
      expect(selection.activeAccelerator, InferenceAccelerator.xnnpack);
    },
  });
}
