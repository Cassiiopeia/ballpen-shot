import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_range_choice.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';

// 3분 영상, 재생 동작 없음
class _StillPlayback extends EditorPlayback {
  @override
  final ValueNotifier<Duration> position = ValueNotifier<Duration>(
    Duration.zero,
  );
  @override
  final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);
  @override
  Duration get videoDuration => const Duration(minutes: 3);
  @override
  Future<void> togglePlayback() async {}
  @override
  Future<void> seekTo(Duration target) async {}
}

void main() {
  AnalysisRange? chosen;

  Future<(AppLocalizations, ProviderContainer)> open(
    WidgetTester tester,
  ) async {
    chosen = null;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildBsTheme(),
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () async => chosen = await Navigator.of(context).push(
                MaterialPageRoute<AnalysisRange>(
                  builder: (_) => Scaffold(
                    body: EditorRangeChoice(
                      playback: _StillPlayback(),
                      video: const ColoredBox(color: Colors.green),
                      videoAspectRatio: 9 / 16,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(EditorRangeChoice)),
    );
    container
        .read(editorProvider.notifier)
        .attachVideoDuration(const Duration(minutes: 3));
    return (
      await AppLocalizations.delegate.load(const Locale('ko')),
      container,
    );
  }

  void select(ProviderContainer container, int startSeconds, int endSeconds) =>
      container
          .read(editorProvider.notifier)
          .setTrim(
            ShotTrimRange.clamped(
              start: Duration(seconds: startSeconds),
              end: Duration(seconds: endSeconds),
              videoDuration: const Duration(minutes: 3),
            ),
          );

  testWidgets('returns the selected range', (WidgetTester tester) async {
    final (AppLocalizations texts, ProviderContainer container) = await open(
      tester,
    );
    select(container, 40, 62);
    await tester.pump();
    await tester.tap(find.text(texts.analysisRangeStart));
    await tester.pumpAndSettle();
    expect(
      chosen,
      const AnalysisRange(
        start: Duration(seconds: 40),
        end: Duration(seconds: 62),
      ),
    );
  });

  testWidgets('too short range cannot start', (WidgetTester tester) async {
    final (AppLocalizations texts, ProviderContainer container) = await open(
      tester,
    );
    select(container, 40, 42);
    await tester.pump();
    expect(find.text(texts.analysisRangeTooShort(5)), findsOneWidget);
    await tester.tap(find.text(texts.analysisRangeStart));
    await tester.pumpAndSettle();
    expect(find.byType(EditorRangeChoice), findsOneWidget);
  });
}
