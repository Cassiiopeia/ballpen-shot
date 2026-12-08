import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

/// ORT 세션 입력 1개 > 출력 1개 float32 실행 (입출력 텐서는 성공·실패 공통 해제)
abstract final class OrtSingleOutputRunner {
  /// 입력 1개 > 지정 출력 1개 float32 (입력 텐서는 성공·실패 공통 해제)
  static Future<Float32List> run(
    OrtSession session,
    String inputName,
    Float32List input,
    List<int> shape,
    String outputName,
  ) async {
    final OrtValue inputValue = await OrtValue.fromList(input, shape);
    try {
      return await _runWithInput(session, inputName, inputValue, outputName);
    } finally {
      await inputValue.dispose();
    }
  }

  /// 만들어 둔 입력 텐서 > 지정 출력 1개 float32 (출력 텐서는 성공·실패 공통 전부 해제)
  static Future<Float32List> _runWithInput(
    OrtSession session,
    String inputName,
    OrtValue inputValue,
    String outputName,
  ) async {
    Map<String, OrtValue> outputs = <String, OrtValue>{};
    try {
      outputs = await session.run(<String, OrtValue>{inputName: inputValue});
      final List<dynamic> flattened = await outputs[outputName]!
          .asFlattenedList();
      return flattened is Float32List
          ? flattened
          : Float32List.fromList(<double>[
              for (final dynamic element in flattened)
                (element as num).toDouble(),
            ]);
    } finally {
      for (final OrtValue output in outputs.values) {
        await output.dispose();
      }
    }
  }
}
