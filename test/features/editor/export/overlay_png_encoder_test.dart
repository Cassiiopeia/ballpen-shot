import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/presentation/export/overlay_png_encoder.dart';

void main() {
  // 저장 결과가 Flutter PNG 인코더와 같아야 함: 절반은 짝수 쪽 (#550)
  test('실수값은 16비트로 옮길 때 절반이면 짝수, 범위 밖은 잘라냄', () {
    final Uint8List png = encodeOverlayPng(
      Float32List.fromList(<double>[1 / 510, 3 / 510, -0.1, 1.2]),
      1,
      1,
    );
    // 서명 8 + IHDR 25 뒤: IDAT 길이 4 + 종류 4 + 내용
    final int length = ByteData.sublistView(png, 33, 37).getUint32(0);
    final List<int> row = zlib.decode(png.sublist(41, 41 + length));
    expect(row, <int>[0, 0, 128, 1, 130, 0, 0, 255, 255]);
  });
}
