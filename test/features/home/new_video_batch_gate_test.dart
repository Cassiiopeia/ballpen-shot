import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/analysis_limit/application/remaining_analysis_provider.dart';
import 'package:ballpen_shot/features/home/presentation/new_video_gate.dart';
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
  tearDown(() => folder.deleteSync(recursive: true));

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
}
