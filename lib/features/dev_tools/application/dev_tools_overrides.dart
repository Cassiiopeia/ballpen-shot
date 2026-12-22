import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulating_ad_gateway.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulating_auto_track_service.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulating_shot_repository.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';

/// 상황 흉내 덮개를 앱 저장소·분석 서비스에 씌우는 provider 교체 목록 (main 에서 개발 도구 가능 빌드만 전달)
/// 처음 실행·보관함 많음 흉내는 켜고 끌 때 보관함을 다시 읽어야 해서 그 값만 구독
List<Override> buildDevToolsOverrides() => <Override>[
  shotRepositoryProvider.overrideWith((Ref ref) {
    ref.watch(
      devSimulationProvider.select(
        (DevSimulation simulation) => (
          simulation.isFirstRunSimulated,
          simulation.isLargeLibrarySimulated,
        ),
      ),
    );
    return DevSimulatingShotRepository(
      inner: createDefaultShotRepository(ref),
      readSimulation: () => ref.read(devSimulationProvider),
    );
  }),
  adGatewayProvider.overrideWith(
    (Ref ref) => DevSimulatingAdGateway(
      inner: createDefaultAdGateway(),
      readSimulation: () => ref.read(devSimulationProvider),
    ),
  ),
  autoTrackServiceProvider.overrideWith(
    (Ref ref) => DevSimulatingAutoTrackService(
      inner: createDefaultAutoTrackService(ref),
      readSimulation: () => ref.read(devSimulationProvider),
    ),
  ),
];
