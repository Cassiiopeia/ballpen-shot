import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/analysis_limit/application/remaining_analysis_provider.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/home/presentation/home_video_import_flow.dart';
import 'package:ballpen_shot/features/home/presentation/new_video_gate.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_state.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';

void main() {
  late Directory folder;
  late List<String> videoPaths;
  List<String>? accepted;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('batch_gate');
    videoPaths = <String>[
      for (final String name in <String>['first.mp4', 'second.mp4'])
        (File('${folder.path}/$name')..createSync()).path,
    ];
    accepted = null;
  });
  tearDown(() {
    // 임시 사본 삭제가 빈 폴더까지 지움
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  });

  // 남은 분석 수 제한 없음(PRO), 영상 하나의 길이를 받아 확인 흐름 실행
  Future<AppLocalizations> startBatch(
    WidgetTester tester, {
    required Duration eachDuration,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // 저장된 등급·오늘 분석 수 읽기가 파일 없이 끝나게
          appPreferenceStoreProvider.overrideWithValue(
            MemoryAppPreferenceStore(),
          ),
          remainingAnalysisCountProvider.overrideWithValue(null),
        ],
        child: MaterialApp(
          theme: buildBsTheme(),
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (BuildContext context, WidgetRef ref, _) => TextButton(
              onPressed: () async => accepted = await confirmNewVideoBatch(
                context,
                ref,
                videoPaths,
                readVideoDuration: (_) async => eachDuration,
              ),
              child: const Text('start'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('start'));
    await tester.pumpAndSettle();
    return AppLocalizations.delegate.load(const Locale('ko'));
  }

  testWidgets('short total starts without asking', (WidgetTester tester) async {
    await startBatch(tester, eachDuration: const Duration(seconds: 1));
    expect(accepted, videoPaths);
  });

  testWidgets('long total asks once and analyzes all', (
    WidgetTester tester,
  ) async {
    final AppLocalizations texts = await startBatch(
      tester,
      eachDuration: const Duration(hours: 1),
    );
    // 큰 제목은 낱말이 갈리지 않게 이어 그림
    expect(
      find.text(KoreanLineBreak.keepWordsWhole(texts.longVideosTitle(2))),
      findsOneWidget,
    );
    await tester.tap(find.text(texts.longVideoAnalyze));
    await tester.pumpAndSettle();
    expect(accepted, videoPaths);
  });

  testWidgets('every exit of a multiple pick returns to idle (#997)', (
    WidgetTester tester,
  ) async {
    final AppLocalizations texts = await AppLocalizations.delegate.load(
      const Locale('ko'),
    );
    // 행: 이름, 남은 분석 수, 영상 길이, 고르기 동작, 확인창에서 누를 것
    final List<
      ({
        String name,
        int? remaining,
        Duration eachDuration,
        _PickBehavior behavior,
        String? tapText,
        bool isImportExpected,
      })
    >
    rows =
        <
          ({
            String name,
            int? remaining,
            Duration eachDuration,
            _PickBehavior behavior,
            String? tapText,
            bool isImportExpected,
          })
        >[
          (
            name: 'limit dialog cancel',
            remaining: 1,
            eachDuration: const Duration(seconds: 1),
            behavior: _PickBehavior.multiple,
            tapText: texts.commonCancel,
            isImportExpected: false,
          ),
          (
            name: 'card cancel during copy, then long dialog cancel',
            remaining: null,
            eachDuration: const Duration(hours: 1),
            behavior: _PickBehavior.cancelledByCard,
            tapText: texts.commonCancel,
            isImportExpected: false,
          ),
          (
            name: 'no video could be copied',
            remaining: null,
            eachDuration: Duration.zero,
            behavior: _PickBehavior.nothingCopied,
            tapText: null,
            isImportExpected: false,
          ),
          (
            name: 'picker throws',
            remaining: null,
            eachDuration: Duration.zero,
            behavior: _PickBehavior.throws,
            tapText: null,
            isImportExpected: false,
          ),
          (
            name: 'accepted keeps state for the import',
            remaining: null,
            eachDuration: const Duration(seconds: 1),
            behavior: _PickBehavior.multiple,
            tapText: null,
            isImportExpected: true,
          ),
        ];
    for (final row in rows) {
      final List<String> pickedPaths = <String>[
        for (final String name in <String>['first.mp4', 'second.mp4'])
          (File('${folder.path}/$name')..createSync(recursive: true)).path,
      ];
      final _RecordingCoordinator coordinator = _RecordingCoordinator();
      final ProviderContainer container = ProviderContainer(
        overrides: [
          appPreferenceStoreProvider.overrideWithValue(
            MemoryAppPreferenceStore(),
          ),
          remainingAnalysisCountProvider.overrideWithValue(row.remaining),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            key: UniqueKey(),
            theme: buildBsTheme(),
            locale: const Locale('ko'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: _ImportHost(
              picker: _FakePicker(
                row.behavior,
                pickedPaths,
                row.eachDuration,
                () => container
                    .read(videoImportProvider.notifier)
                    .requestCancel(),
              ),
              coordinator: coordinator,
            ),
          ),
        ),
      );
      // 파일 삭제는 실제 IO 라 가짜 시간 밖에서 진행시킴
      Future<void> settle() async {
        for (int round = 0; round < 40; round++) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
      }

      await tester.tap(find.text('pick'));
      await settle();
      if (row.tapText != null) {
        await tester.tap(find.text(row.tapText!));
        await settle();
      }
      final _ImportHostState host = tester.state(find.byType(_ImportHost));
      expect(host.isOpeningVideo, isFalse, reason: row.name);
      expect(
        container.read(videoImportProvider).phase,
        row.isImportExpected
            ? VideoImportPhase.preparing
            : VideoImportPhase.idle,
        reason: row.name,
      );
      expect(
        coordinator.importedPaths,
        row.isImportExpected ? pickedPaths : isEmpty,
        reason: row.name,
      );
      // 거절한 영상의 임시 사본은 남지 않음
      if (row.tapText != null) {
        expect(
          pickedPaths.where((String path) => File(path).existsSync()),
          isEmpty,
          reason: row.name,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    }
  });

  testWidgets('obsolete confirm closes itself and leaves the page (#992)', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> isObsolete = ValueNotifier<bool>(false);
    bool? isConfirmed;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildBsTheme(),
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () async => isConfirmed = await showBsConfirmDialog(
              context: context,
              title: 'stop?',
              confirmLabel: 'stop',
              cancelLabel: 'keep',
              isObsolete: isObsolete,
            ),
            child: const Text('ask'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
    isObsolete.value = true;
    await tester.pump();
    // 닫히는 중에 확인을 눌러도 아래 화면은 그대로
    await tester.tap(find.text('stop'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(isConfirmed, isFalse);
    expect(find.text('stop?'), findsNothing);
    expect(find.text('ask'), findsOneWidget);
  });
}

/// 고르기 동작: 여러 개, 복사 중 카드 취소, 하나도 복사 못 함, 예외
enum _PickBehavior { multiple, cancelledByCard, nothingCopied, throws }

class _FakePicker extends SwingVideoPicker {
  const _FakePicker(
    this.behavior,
    this.videoPaths,
    this.eachDuration,
    this.pressCardCancel,
  );

  final _PickBehavior behavior;
  final List<String> videoPaths;
  final Duration eachDuration;
  final VoidCallback pressCardCancel;

  @override
  Future<SwingVideoPickResult> pickAndOpen({
    VoidCallback? onCopyStarted,
  }) async {
    onCopyStarted?.call();
    if (behavior == _PickBehavior.throws) throw StateError('pick');
    if (behavior == _PickBehavior.cancelledByCard) pressCardCancel();
    return SwingVideoPickResult.multiple(
      behavior == _PickBehavior.nothingCopied ? <String>[] : videoPaths,
    );
  }

  @override
  Future<Duration?> readVideoDuration(String videoFilePath) async =>
      eachDuration;
}

class _RecordingCoordinator implements BackgroundAnalysisCoordinator {
  List<String> importedPaths = <String>[];

  @override
  Future<void> importVideos(
    List<String> sourceVideoPaths, {
    required Future<double?> Function(String videoFilePath)
    readVideoAspectRatio,
  }) async => importedPaths = sourceVideoPaths;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ImportHost extends ConsumerStatefulWidget {
  const _ImportHost({required this.picker, required this.coordinator});

  final SwingVideoPicker picker;
  final BackgroundAnalysisCoordinator coordinator;

  @override
  ConsumerState<_ImportHost> createState() => _ImportHostState();
}

class _ImportHostState extends ConsumerState<_ImportHost>
    with HomeVideoImportFlow<_ImportHost> {
  @override
  SwingVideoPicker get videoPicker => widget.picker;
  @override
  BackgroundAnalysisCoordinator get analysisCoordinator => widget.coordinator;
  @override
  void commitPendingDeletion() {}
  @override
  EditorSession createShotSession(Shot shot) => throw UnimplementedError();
  @override
  Future<EditorSession> createNewVideoSession(String? sourceVideoPath) =>
      throw UnimplementedError();

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: onPickVideoPressed, child: const Text('pick'));
}
