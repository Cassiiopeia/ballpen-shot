import 'dart:io';

import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('폴더가 아직 없어도 파일 교체 쓰기가 성공 (#490)', () async {
    final Directory root = await Directory.systemTemp.createTemp('atomic');
    addTearDown(() => root.delete(recursive: true));
    final File target = File('${root.path}/inference_marker/preferences.json');

    await AtomicFileWriter.replaceString(target, '{"a":1}');

    expect(await target.readAsString(), '{"a":1}');
  });
}
