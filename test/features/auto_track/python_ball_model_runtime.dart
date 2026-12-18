import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';

/// 시험용 모델 실행기: 개발 컴퓨터 Python onnxruntime 서버 (앱과 같은 ONNX 파일, flutter test 에서 플러그인 대신)
/// 서버 명령 예: `python3 ort_server.py <모델 폴더> 1` (요청 한 줄 JSON + float32 바이트)
class PythonBallModelRuntime implements BallModelRuntime {
  @override
  Future<void> releaseIdleSessions() async {}

  PythonBallModelRuntime._(this._process) {
    _process.stdout.listen(_onBytes);
    _process.stderr.transform(utf8.decoder).listen(stderr.write);
  }

  /// 서버 시작 (명령 문자열을 공백으로 나눔)
  static Future<PythonBallModelRuntime> start(String command) async {
    final List<String> parts = command.split(' ');
    return PythonBallModelRuntime._(
      await Process.start(parts.first, parts.sublist(1)),
    );
  }

  final Process _process;
  final BytesBuilder _buffer = BytesBuilder();
  Completer<Float32List>? _waiting;
  // 비용 통계: 종류별 추론 호출 수와 서버 추론 ms 합
  final Map<String, int> callCountByModel = <String, int>{};
  final Map<String, double> inferenceMillisecondsByModel = <String, double>{};
  String _currentModel = '';

  @override
  String get threadSettingLabel => 'python ort server';

  @override
  String get acceleratorLabel => 'python ort server';

  @override
  Future<Float32List> predictHeatmap(
    BallHeatmapModelKind kind,
    Float32List frames, {
    required int height,
    required int width,
  }) => _request(kind.name, frames, <int>[1, 9, height, width]);

  @override
  Future<double> scoreImpactSound(Float32List logMel) async =>
      (await _request('sound', logMel, <int>[1, 1, 64, 40])).first;

  // 서버 세션은 서버 수명 동안 유지 (메모리 반환은 앱 실행기 몫)
  @override
  Future<T> useHeatmapSessions<T>(Future<T> Function() analysis) => analysis();

  Future<void> close() async {
    await _process.stdin.close();
    await _process.exitCode;
  }

  /// 요청 하나씩 차례로 (실행기는 앱처럼 한 번에 하나)
  Future<Float32List> _request(
    String model,
    Float32List input,
    List<int> shape,
  ) {
    final Completer<Float32List> completer = Completer<Float32List>();
    _waiting = completer;
    _currentModel = model;
    _process.stdin.add(
      utf8.encode(
        '${jsonEncode(<String, Object>{'model': model, 'shape': shape})}\n',
      ),
    );
    _process.stdin.add(
      input.buffer.asUint8List(input.offsetInBytes, input.lengthInBytes),
    );
    return completer.future;
  }

  /// 응답 조립: 머리 줄(JSON) > 출력 바이트
  void _onBytes(List<int> chunk) {
    _buffer.add(chunk);
    final Uint8List pending = _buffer.toBytes();
    final int newline = pending.indexOf(10);
    if (newline < 0) return;
    final Map<String, dynamic> header =
        jsonDecode(utf8.decode(pending.sublist(0, newline)))
            as Map<String, dynamic>;
    final int count = (header['shape'] as List<dynamic>).fold<int>(
      1,
      (int product, dynamic size) => product * (size as int),
    );
    final int end = newline + 1 + count * 4;
    if (pending.length < end) return;
    final Float32List output = Float32List.fromList(
      Uint8List.fromList(
        pending.sublist(newline + 1, end),
      ).buffer.asFloat32List(),
    );
    _buffer.clear();
    _buffer.add(pending.sublist(end));
    callCountByModel[_currentModel] =
        (callCountByModel[_currentModel] ?? 0) + 1;
    inferenceMillisecondsByModel[_currentModel] =
        (inferenceMillisecondsByModel[_currentModel] ?? 0) +
        (header['ms'] as num).toDouble();
    _waiting!.complete(output);
  }
}
