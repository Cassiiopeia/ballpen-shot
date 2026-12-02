import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_e2e_inputs.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_log_filter.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulating_auto_track_service.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulating_shot_repository.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';

const List<String> _logLines = <String>[
  '10:00:00.000 I [app launch] started',
  '10:00:01.000 I [auto track analyze] start',
  '10:00:02.000 E [auto track failed] timed out',
  '10:00:03.000 W [shot library save] slow',
];

ShotContent _content() => ShotContent(style: trajectoryPresets.first.style);

void main() {
  group('DevLogFilter', () {
    test('전체: 최신순으로 뒤집음', () {
      final List<String> lines = DevLogFilter.apply(
        oldestFirstLines: _logLines,
        scope: DevLogScope.all,
      );
      expect(lines.first, _logLines.last);
      expect(lines, hasLength(4));
    });

    test('자동 감지: [auto track 접두사만', () {
      expect(
        DevLogFilter.apply(
          oldestFirstLines: _logLines,
          scope: DevLogScope.autoTrack,
        ),
        hasLength(2),
      );
    });

    test('오류: 단계 E 줄만', () {
      final List<String> lines = DevLogFilter.apply(
        oldestFirstLines: _logLines,
        scope: DevLogScope.errorOnly,
      );
      expect(lines, <String>[_logLines[2]]);
    });

    test('검색: 대소문자 무시', () {
      expect(
        DevLogFilter.apply(
          oldestFirstLines: _logLines,
          scope: DevLogScope.all,
          searchText: 'TIMED OUT',
        ),
        <String>[_logLines[2]],
      );
    });
  });

  group('DevSimulatingShotRepository', () {
    test('처음 실행 흉내: 저장소에 샷이 있어도 빈 색인', () async {
      final MemoryShotRepository inner = MemoryShotRepository(
        initialIndex: ShotLibraryIndex(
          shots: <Shot>[
            Shot(
              id: 'a',
              videoRelativePath: 'shots/a.mp4',
              content: _content(),
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
          ],
        ),
      );
      DevSimulation simulation = const DevSimulation(isFirstRunSimulated: true);
      final DevSimulatingShotRepository repository =
          DevSimulatingShotRepository(
            inner: inner,
            readSimulation: () => simulation,
          );
      expect((await repository.loadIndex()).shots, isEmpty);
      simulation = const DevSimulation();
      expect((await repository.loadIndex()).shots, hasLength(1));
    });

    test('저장 실패 흉내: 바꾸는 작업이 예외', () async {
      final DevSimulatingShotRepository repository =
          DevSimulatingShotRepository(
            inner: MemoryShotRepository(),
            readSimulation: () =>
                const DevSimulation(isSaveFailureSimulated: true),
          );
      expect(
        () => repository.deleteShots(<String>{'a'}),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('DevSimulatingAutoTrackService', () {
    test('결과 강제: 지정 시각부터 간격을 두고 확정 타구 N개', () {
      final AutoTrackResult forcedResult =
          DevSimulatingAutoTrackService.buildForcedResult(
            flightCount: 3,
            firstImpactSeconds: 5,
          );
      expect(forcedResult.confirmedShots, hasLength(3));
      expect(
        forcedResult.confirmedShots.first.impactTime,
        const Duration(seconds: 5),
      );
      expect(
        forcedResult.confirmedShots.last.impactTime,
        const Duration(seconds: 13),
      );
      expect(forcedResult.confirmedShots.first.points, isNotEmpty);
    });

    test('분석 실패 흉내: AutoTrackFailedException', () async {
      final DevSimulatingAutoTrackService service =
          DevSimulatingAutoTrackService(
            inner: const AutoTrackService(),
            readSimulation: () =>
                const DevSimulation(isAnalysisFailureSimulated: true),
          );
      await expectLater(
        service.analyze(
          frameSource: _UnusedSource(),
          audioSource: _UnusedSource(),
          run: AutoTrackRun(),
        ),
        throwsA(isA<AutoTrackFailedException>()),
      );
    });
  });

  test('DevE2eInputs: 영상 확장자만 이름순으로 나열', () async {
    final Directory directory = await Directory.systemTemp.createTemp('e2e');
    addTearDown(() => directory.delete(recursive: true));
    for (final String name in <String>['b.mp4', 'a.MOV', 'note.txt']) {
      await File('${directory.path}/$name').writeAsString('x');
    }
    final List<File> files = await DevE2eInputs.listVideoFiles(directory);
    expect(files.map((File file) => file.uri.pathSegments.last), <String>[
      'a.MOV',
      'b.mp4',
    ]);
  });

  test('DevSimulation: 켜진 흉내 이름과 점 표시 대상', () {
    const DevSimulation none = DevSimulation();
    expect(none.hasActiveSimulation, isFalse);
    final DevSimulation active = none.copyWith(
      isSlowAnalysisSimulated: true,
      forcedFlightCount: 2,
    );
    expect(active.hasActiveSimulation, isTrue);
    expect(active.activeNames, <String>['slowAnalysis', 'forcedFlights:2']);
  });
}

// 실제로 읽지 않는 소스 (실패 흉내는 읽기 전에 예외)
class _UnusedSource implements SwingFrameSource, SwingAudioSource {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('source must not be read');
}
