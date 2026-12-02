import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auto_track/auto_track_test_factory.dart';
import '../auto_track/synthetic_swing_source.dart';
import 'editor_layout_test_harness.dart';

const String _hintMessage = '공 위치를 찍어 주세요';

List<Override> _createOverrides(
  FakeAutoTrackService service, {
  bool isSupported = true,
}) => <Override>[
  isAutoTrackSupportedProvider.overrideWithValue(isSupported),
  autoTrackServiceProvider.overrideWithValue(service),
  swingSourcesFactoryProvider.overrideWithValue((String videoPath) {
    final SyntheticSwingSource source = SyntheticSwingSource(
      const SyntheticSwingScene(),
    );
    return (
      frameSource: source as SwingFrameSource,
      audioSource: source as SwingAudioSource,
    );
  }),
];

AutoTrackNotifier _readNotifier(WidgetTester tester) =>
    readEditorContainer(tester).read(autoTrackProvider.notifier);

void main() {
  testWidgets('분석 중에는 공 위치 안내를 숨김', (WidgetTester tester) async {
    final FakeAutoTrackService service = FakeAutoTrackService();
    await pumpEditorLayout(tester, overrides: _createOverrides(service));
    expect(find.text(_hintMessage), findsOneWidget);

    _readNotifier(tester).start('video.mp4');
    await tester.pumpAndSettle();
    expect(find.text(_hintMessage), findsNothing);
  });

  testWidgets('확정 타구가 있으면 안내를 숨기고 점은 직접 찍을 수 있음', (WidgetTester tester) async {
    final FakeAutoTrackService service = FakeAutoTrackService();
    await pumpEditorLayout(tester, overrides: _createOverrides(service));
    _readNotifier(tester).start('video.mp4');
    await tester.pump();
    service.complete(createTestResult(confirmedTimes: const <double>[1]));
    await tester.pumpAndSettle();
    expect(find.text(_hintMessage), findsNothing);
    await tester.pump(AutoTrackNotifier.noticeDuration);
    await tester.pumpAndSettle();

    await tester.tapAt(findViewportPosition(tester, const Offset(0.4, 0.3)));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, isNotEmpty);
  });

  testWidgets('후보만 있어도 안내를 숨김', (WidgetTester tester) async {
    final FakeAutoTrackService service = FakeAutoTrackService();
    await pumpEditorLayout(tester, overrides: _createOverrides(service));
    _readNotifier(tester).start('video.mp4');
    await tester.pump();
    service.complete(createTestResult(possibleTimes: const <double>[2]));
    await tester.pump(AutoTrackNotifier.noticeDuration);
    await tester.pumpAndSettle();
    expect(find.text(_hintMessage), findsNothing);
  });

  testWidgets('분석이 끝나 아무것도 못 찾으면 안내를 보여 줌', (WidgetTester tester) async {
    final FakeAutoTrackService service = FakeAutoTrackService();
    await pumpEditorLayout(tester, overrides: _createOverrides(service));
    _readNotifier(tester).start('video.mp4');
    await tester.pump();
    service.complete(createTestResult());
    await tester.pumpAndSettle();
    expect(find.text(_hintMessage), findsOneWidget);
  });

  testWidgets('분석이 실패하거나 취소되면 안내를 보여 줌', (WidgetTester tester) async {
    final FakeAutoTrackService service = FakeAutoTrackService();
    await pumpEditorLayout(tester, overrides: _createOverrides(service));
    final AutoTrackNotifier notifier = _readNotifier(tester);
    notifier.start('video.mp4');
    await tester.pump();
    service.fail(StateError('read failed'));
    await tester.pumpAndSettle();
    expect(find.text(_hintMessage), findsOneWidget);

    notifier.start('video.mp4');
    await tester.pump();
    expect(find.text(_hintMessage), findsNothing);
    notifier.cancel();
    await tester.pumpAndSettle();
    expect(find.text(_hintMessage), findsOneWidget);
  });

  testWidgets('분석 불가 환경(웹)에서는 안내를 계속 보여 줌', (WidgetTester tester) async {
    final FakeAutoTrackService service = FakeAutoTrackService();
    await pumpEditorLayout(
      tester,
      overrides: _createOverrides(service, isSupported: false),
    );
    _readNotifier(tester).start('video.mp4');
    await tester.pumpAndSettle();
    expect(service.analyzeCallCount, 0);
    expect(find.text(_hintMessage), findsOneWidget);
  });

  testWidgets('대기열에서 끝난 결과를 넘기면 다시 분석하지 않고 바로 반영', (WidgetTester tester) async {
    final FakeAutoTrackService service = FakeAutoTrackService();
    await pumpEditorLayout(tester, overrides: _createOverrides(service));
    _readNotifier(tester).useFinishedResult(
      'video.mp4',
      createTestResult(confirmedTimes: const <double>[1, 3]),
    );
    await tester.pumpAndSettle();
    expect(service.analyzeCallCount, 0);
    expect(readEditorState(tester).flights, hasLength(2));
    expect(find.text(_hintMessage), findsNothing);
    await tester.pump(AutoTrackNotifier.noticeDuration);
  });
}
