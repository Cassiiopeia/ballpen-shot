import 'dart:io';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/core/preferences/file_app_preference_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ProviderContainer _createContainer(AppPreferenceStore store) {
  final ProviderContainer container = ProviderContainer(
    overrides: [appPreferenceStoreProvider.overrideWithValue(store)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('디버그 모드: 기본 꺼짐, 켜면 저장되고 새로 열어도 켜진 채로 불러옴', () async {
    final MemoryAppPreferenceStore store = MemoryAppPreferenceStore();
    final ProviderContainer container = _createContainer(store);
    expect(container.read(isDebugModeEnabledProvider), isFalse);

    await container
        .read(debugModeProvider.notifier)
        .setEnabled(isEnabled: true);
    expect(container.read(isDebugModeEnabledProvider), isTrue);
    expect(
      await store.readBool(DebugModeNotifier.debugModePreferenceKey),
      isTrue,
    );

    final ProviderContainer reopened = _createContainer(store);
    expect(reopened.read(isDebugModeEnabledProvider), isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(reopened.read(isDebugModeEnabledProvider), isTrue);
  });

  test('파일 저장소: 쓴 값을 다시 읽음, 깨진 파일은 값 없음', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'ballpen_preferences_test',
    );
    addTearDown(() => directory.delete(recursive: true));
    final FileAppPreferenceStore store = FileAppPreferenceStore(
      resolveDirectory: () async => directory,
    );
    expect(await store.readBool('isSampleEnabled'), isNull);
    await store.writeBool('isSampleEnabled', isEnabled: true);
    expect(await store.readBool('isSampleEnabled'), isTrue);

    await File(
      '${directory.path}/${FileAppPreferenceStore.preferenceFileName}',
    ).writeAsString('{broken');
    expect(await store.readBool('isSampleEnabled'), isNull);
  });
}
