import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

import 'ort_bridge_native.dart';

/// 닫는 중인 isolate 에는 요청을 보내지 않음 (정상 닫힘과 겹친 것: 호출자가 새 isolate 로 다시 시도)
class NativeSessionsClosedException implements Exception {
  const NativeSessionsClosedException();
}

/// 안드로이드 CPU 히트맵 추론: ONNX Runtime 직접 호출, 텐서 복사 최소 (#675)
/// 전용 isolate 1개가 세션을 갖고 요청을 순서대로 실행 (플러그인의 직렬 백그라운드 큐와 같은 순서)
class AndroidNativeHeatmapSessions {
  AndroidNativeHeatmapSessions({
    required this.inputName,
    required this.outputName,
    required this.sessionConfigs,
  });

  final String inputName;
  final String outputName;
  final Map<String, String> sessionConfigs;

  Future<_WorkerHandle>? _worker;

  /// 모델 자산 + 입력 > 히트맵
  /// 닫힘과 겹치면 [NativeSessionsClosedException], 추론·isolate 실패는 StateError (호출자가 플러그인 경로로 전환)
  Future<Float32List> predict(
    String asset,
    Float32List frames,
    List<int> shape,
  ) async {
    final _WorkerHandle worker = await (_worker ??= _WorkerHandle.spawn());
    await (worker.openedModels[asset] ??= _open(worker, asset));
    final TransferableTypedData output = await worker
        .request<TransferableTypedData>(<Object>[
          'run',
          asset,
          TransferableTypedData.fromList(<TypedData>[frames]),
          shape,
        ]);
    return output.materialize().asFloat32List();
  }

  /// 세션 전부 해제 > isolate 종료 (만든 적 없으면 아무것도 안 함)
  /// 먼저 보낸 요청은 순서대로 끝난 뒤 닫힘
  Future<void> close() async {
    final Future<_WorkerHandle>? worker = _worker;
    _worker = null;
    if (worker == null) return;
    try {
      await (await worker).close();
    } on Object {
      // 시작에 실패했거나 이미 죽은 isolate 는 정리할 것 없음
    }
  }

  Future<void> _open(_WorkerHandle worker, String asset) async {
    final ByteData model = await rootBundle.load(asset);
    await worker.request<bool>(<Object>[
      'open',
      asset,
      TransferableTypedData.fromList(<TypedData>[
        model.buffer.asUint8List(model.offsetInBytes, model.lengthInBytes),
      ]),
      <String>[inputName, outputName],
      sessionConfigs,
    ]);
  }
}

/// 추론 isolate 1개의 요청·응답 (닫기·종료 뒤에는 대기 요청이 남지 않음)
class _WorkerHandle {
  _WorkerHandle._();

  // 응답·종료·오류를 한 포트로 받음 (보낸 순서대로 도착: 응답 처리 뒤에 종료 알림)
  final ReceivePort _inbox = ReceivePort();
  final Completer<SendPort> _ready = Completer<SendPort>();
  final Map<int, Completer<Object?>> _pending = <int, Completer<Object?>>{};
  // 이 isolate 에 세션을 만든(만드는 중인) 모델 자산
  final Map<String, Future<void>> openedModels = <String, Future<void>>{};
  int _nextRequestId = 0;
  bool _isClosing = false;
  bool _isDead = false;

  static Future<_WorkerHandle> spawn() async {
    final _WorkerHandle worker = _WorkerHandle._();
    worker._inbox.listen(worker._onMessage);
    try {
      await Isolate.spawn(
        _runWorker,
        worker._inbox.sendPort,
        onExit: worker._inbox.sendPort,
        onError: worker._inbox.sendPort,
      );
      await worker._ready.future;
    } on Object {
      worker._inbox.close();
      rethrow;
    }
    return worker;
  }

  /// 요청 1건 > 응답 (문자열 응답은 오류 문구)
  Future<T> request<T>(List<Object> command) async {
    if (_isClosing) throw const NativeSessionsClosedException();
    // 닫지 않았는데 죽은 isolate 는 실패 (다시 시도하지 않음)
    if (_isDead) throw StateError('native ort: isolate exited');
    final int id = _nextRequestId++;
    final Completer<Object?> reply = Completer<Object?>();
    _pending[id] = reply;
    (await _ready.future).send(<Object>[id, ...command]);
    final Object? response = await reply.future;
    if (response is T) return response;
    throw StateError('native ort: $response');
  }

  /// 닫기 요청 뒤에는 새 요청을 받지 않음
  Future<void> close() {
    if (_isClosing) return Future<void>.value();
    final Future<bool> closed = request<bool>(<Object>['close']);
    _isClosing = true;
    return closed;
  }

  /// SendPort: 준비 끝, [번호, 결과]: 응답, [문구, 스택]: 잡지 못한 오류, null: isolate 종료
  void _onMessage(Object? message) {
    if (message is SendPort) {
      _ready.complete(message);
    } else if (message is List && message.first is int) {
      _pending.remove(message[0] as int)?.complete(message[1]);
    } else if (message == null) {
      _onExit();
    }
  }

  /// isolate 종료: 대기 중 요청 전부 오류 응답
  void _onExit() {
    _isDead = true;
    _inbox.close();
    if (!_ready.isCompleted) {
      _ready.completeError(StateError('native ort: isolate exited'));
    }
    for (final Completer<Object?> reply in _pending.values) {
      reply.complete('isolate exited');
    }
    _pending.clear();
  }
}

/// isolate 본문: open(세션 생성) · run(추론) · close(해제 후 종료)
Future<void> _runWorker(SendPort ready) async {
  final ReceivePort commands = ReceivePort();
  ready.send(commands.sendPort);
  final Map<String, _NativeSession> sessions = <String, _NativeSession>{};
  await for (final Object? message in commands) {
    final List<Object?> command = message! as List<Object?>;
    final int id = command[0]! as int;
    void reply(Object result) => ready.send(<Object>[id, result]);
    try {
      switch (command[1]! as String) {
        case 'open':
          final List<String> names = command[4]! as List<String>;
          sessions[command[2]! as String] = _NativeSession.open(
            (command[3]! as TransferableTypedData).materialize().asUint8List(),
            inputName: names[0],
            outputName: names[1],
            configs: command[5]! as Map<String, String>,
          );
          reply(true);
        case 'run':
          final Float32List output = sessions[command[2]! as String]!.run(
            (command[3]! as TransferableTypedData).materialize().asFloat32List(),
            command[4]! as List<int>,
          );
          reply(TransferableTypedData.fromList(<TypedData>[output]));
        case 'close':
          for (final _NativeSession session in sessions.values) {
            session.close();
          }
          reply(true);
          commands.close();
      }
    } on Object catch (error) {
      reply('$error');
    }
  }
}

/// 네이티브 세션 1개와 입출력 이름 (네이티브 메모리는 close 에서 해제)
class _NativeSession {
  _NativeSession._(this._handle, this._inputName, this._outputName);

  // ort_bridge.c ERROR_CAPACITY 와 같아야 함
  static const int _errorCapacity = 512;

  final Pointer<BsOrtSession> _handle;
  final Pointer<Uint8> _inputName;
  final Pointer<Uint8> _outputName;

  static _NativeSession open(
    Uint8List model, {
    required String inputName,
    required String outputName,
    required Map<String, String> configs,
  }) => using((Arena arena) {
    final Pointer<Uint8> modelBytes = arena<Uint8>(model.length)
      ..asTypedList(model.length).setAll(0, model);
    final Pointer<Pointer<Uint8>> keys = arena<Pointer<Uint8>>(configs.length);
    final Pointer<Pointer<Uint8>> values = arena<Pointer<Uint8>>(
      configs.length,
    );
    int index = 0;
    configs.forEach((String key, String value) {
      keys[index] = _text(key, arena);
      values[index] = _text(value, arena);
      index++;
    });
    final Pointer<Uint8> error = arena<Uint8>(_errorCapacity);
    final Pointer<BsOrtSession> handle = bsOrtOpen(
      modelBytes,
      model.length,
      keys,
      values,
      configs.length,
      error,
    );
    if (handle == nullptr) throw StateError(_message(error));
    return _NativeSession._(
      handle,
      _text(inputName, calloc),
      _text(outputName, calloc),
    );
  });

  Float32List run(Float32List input, List<int> shape) => using((Arena arena) {
    final Pointer<Float> inputValues = arena<Float>(input.length)
      ..asTypedList(input.length).setAll(0, input);
    final Pointer<Int64> dimensions = arena<Int64>(shape.length)
      ..asTypedList(shape.length).setAll(0, shape);
    final Pointer<Int64> outputCount = arena<Int64>();
    final Pointer<Uint8> error = arena<Uint8>(_errorCapacity);
    final Pointer<Float> output = bsOrtRun(
      _handle,
      _inputName,
      inputValues,
      input.length,
      dimensions,
      shape.length,
      _outputName,
      outputCount,
      error,
    );
    if (output == nullptr) throw StateError(_message(error));
    try {
      return Float32List.fromList(output.asTypedList(outputCount.value));
    } finally {
      bsOrtFree(output);
    }
  });

  void close() {
    bsOrtClose(_handle);
    calloc
      ..free(_inputName)
      ..free(_outputName);
  }

  /// Dart 문자열 > NUL 로 끝나는 UTF-8
  static Pointer<Uint8> _text(String text, Allocator allocator) {
    final Uint8List bytes = utf8.encode(text);
    final Pointer<Uint8> pointer = allocator<Uint8>(bytes.length + 1);
    pointer.asTypedList(bytes.length + 1)
      ..setAll(0, bytes)
      ..[bytes.length] = 0;
    return pointer;
  }

  static String _message(Pointer<Uint8> error) {
    final Uint8List bytes = error.asTypedList(_errorCapacity);
    final int end = bytes.indexOf(0);
    return utf8.decode(
      bytes.sublist(0, end < 0 ? bytes.length : end),
      allowMalformed: true,
    );
  }
}
