import 'package:ballpen_shot/features/auto_track/application/device_optimization_notifier.dart';
import 'package:ballpen_shot/features/device_tuning/presentation/widgets/device_tuning_pill.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// start() 한 번의 결과를 정하는 가짜: 저장된 결과 불러오기 또는 실제 측정
class _FakeOptimization extends DeviceOptimizationNotifier {
  _FakeOptimization({required this.isStored});

  final bool isStored;

  @override
  Future<void> start() async {
    if (!isStored) emit(DeviceOptimizationStatus.running);
    if (isStored) emit(DeviceOptimizationStatus.done);
  }

  void emit(DeviceOptimizationStatus status) =>
      state = DeviceOptimizationState(status: status);
}

void main() {
  Future<_FakeOptimization> pumpPill(
    WidgetTester tester, {
    required bool isStored,
  }) async {
    final _FakeOptimization fake = _FakeOptimization(isStored: isStored);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [deviceOptimizationProvider.overrideWith(() => fake)],
        child: const MaterialApp(
          home: Scaffold(
            body: DeviceTuningPill(style: BsSurfaceStyle.floatingBar),
          ),
        ),
      ),
    );
    await tester.pump();
    return fake;
  }

  testWidgets('저장된 결과를 불러온 실행은 아무것도 알리지 않음', (WidgetTester tester) async {
    await pumpPill(tester, isStored: true);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(DeviceTuningPill.doneLine), findsNothing);
    expect(find.text(DeviceTuningPill.runningLine), findsNothing);
  });

  testWidgets('금방 끝나면 진행 중 없이 "준비됐어요"만', (WidgetTester tester) async {
    final _FakeOptimization fake = await pumpPill(tester, isStored: false);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(DeviceTuningPill.runningLine), findsNothing);

    fake.emit(DeviceOptimizationStatus.done);
    await tester.pump();
    expect(find.text(DeviceTuningPill.doneLine), findsOneWidget);
    expect(find.text(DeviceTuningPill.runningLine), findsNothing);
    await tester.pumpAndSettle(DeviceTuningPill.doneHold);
  });

  testWidgets('진행 중 > 완료 > 잠시 뒤 사라짐', (WidgetTester tester) async {
    final _FakeOptimization fake = await pumpPill(tester, isStored: false);
    await tester.pump(DeviceTuningPill.runningShowDelay);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(DeviceTuningPill.runningLine), findsOneWidget);

    fake.emit(DeviceOptimizationStatus.done);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(DeviceTuningPill.doneLine), findsOneWidget);

    await tester.pump(DeviceTuningPill.doneHold);
    await tester.pumpAndSettle();
    expect(find.text(DeviceTuningPill.doneLine), findsNothing);
  });
}
