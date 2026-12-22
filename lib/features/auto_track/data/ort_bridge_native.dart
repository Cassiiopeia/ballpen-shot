import 'dart:ffi';

/// native/ort_bridge.c 선언 (안드로이드에서만 빌드)
final class BsOrtSession extends Opaque {}

@Native<
  Pointer<BsOrtSession> Function(
    Pointer<Uint8>,
    Size,
    Pointer<Pointer<Uint8>>,
    Pointer<Pointer<Uint8>>,
    Int32,
    Pointer<Uint8>,
  )
>(symbol: 'bs_ort_open')
external Pointer<BsOrtSession> bsOrtOpen(
  Pointer<Uint8> model,
  int modelLength,
  Pointer<Pointer<Uint8>> keys,
  Pointer<Pointer<Uint8>> values,
  int configCount,
  Pointer<Uint8> error,
);

@Native<
  Pointer<Float> Function(
    Pointer<BsOrtSession>,
    Pointer<Uint8>,
    Pointer<Float>,
    Size,
    Pointer<Int64>,
    Size,
    Pointer<Uint8>,
    Pointer<Int64>,
    Pointer<Uint8>,
  )
>(symbol: 'bs_ort_run')
external Pointer<Float> bsOrtRun(
  Pointer<BsOrtSession> session,
  Pointer<Uint8> inputName,
  Pointer<Float> input,
  int inputCount,
  Pointer<Int64> shape,
  int rank,
  Pointer<Uint8> outputName,
  Pointer<Int64> outputCount,
  Pointer<Uint8> error,
);

@Native<Void Function(Pointer<BsOrtSession>)>(symbol: 'bs_ort_close')
external void bsOrtClose(Pointer<BsOrtSession> session);

@Native<Void Function(Pointer<Float>)>(symbol: 'bs_ort_free')
external void bsOrtFree(Pointer<Float> buffer);
