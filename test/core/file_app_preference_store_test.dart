import 'dart:async';
import 'dart:io';

import 'package:ballpen_shot/core/preferences/file_app_preference_store.dart';

import '../support/table_test_runner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testRows(
    '설정 파일 저장소: 동시에 쓴 서로 다른 키가 모두 남음',
    <String, FutureOr<void> Function()>{
      '거리 단위와 분석 방식을 같은 순간 저장해도 둘 다 읽힘 (한쪽이 덮이면 첫 실행 답이 사라짐)': () async {
        final Directory directory = await Directory.systemTemp.createTemp(
          'preference_store_test',
        );
        addTearDown(() => directory.delete(recursive: true));
        final FileAppPreferenceStore store = FileAppPreferenceStore(
          resolveDirectory: () async => directory,
        );
        await Future.wait(<Future<void>>[
          store.writeString('distanceUnit', 'yard'),
          store.writeString('analysisAccuracyMode', 'best'),
          store.writeBool('hasFinishedIntro', isEnabled: true),
        ]);
        expect(await store.readString('distanceUnit'), 'yard');
        expect(await store.readString('analysisAccuracyMode'), 'best');
        expect(await store.readBool('hasFinishedIntro'), isTrue);
      },
    },
  );
}
