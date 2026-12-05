import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulating_auto_track_service.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulating_shot_repository.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';

/// 상황 흉내 덮개를 앱 저장소·분석 서비스에 씌우는 provider 교체 목록 (main 에서 개발 도구 가능 빌드만 전달)
/// 처음 실행 흉내는 켜고 끌 때 보관함을 다시 읽어야 해서 그 값만 구독
/// 학습 모델 경로는 실기기 속도 해결 전까지 APP_BALL_MODEL=true 로 빌드할 때만 켬 (#166, 웹은 ONNX 실행기 없음)
// 실기기 속도 측정용 시험 빌드 (#166): 모델 기본 켬, APP_BALL_MODEL=false 로만 끔 (main 머지 금지)
const bool _isBallModelBuildEnabled = bool.fromEnvironment(
  'APP_BALL_MODEL',
  defaultValue: true,
);

List<Override> buildDevToolsOverrides() => <Override>[
  isBallModelEnabledProvider.overrideWith(
    (Ref ref) => _isBallModelBuildEnabled && !kIsWeb,
  ),
  shotRepositoryProvider.overrideWith((Ref ref) {
    ref.watch(
      devSimulationProvider.select(
        (DevSimulation simulation) => simulation.isFirstRunSimulated,
      ),
    );
    return DevSimulatingShotRepository(
      inner: createDefaultShotRepository(),
      readSimulation: () => ref.read(devSimulationProvider),
    );
  }),
  autoTrackServiceProvider.overrideWith(
    (Ref ref) => DevSimulatingAutoTrackService(
      inner: createDefaultAutoTrackService(ref),
      readSimulation: () => ref.read(devSimulationProvider),
    ),
  ),
];
