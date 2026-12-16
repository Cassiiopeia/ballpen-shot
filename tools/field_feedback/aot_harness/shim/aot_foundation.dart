// AOT 하네스용 flutter/foundation 대체 (앱 release 의 compute = Isolate.run 과 같음)
import 'dart:async';
import 'dart:isolate';

export 'dart:typed_data';

typedef ValueChanged<T> = void Function(T value);
typedef ValueSetter<T> = void Function(T value);
typedef ValueGetter<T> = T Function();
typedef VoidCallback = void Function();
typedef AsyncCallback = Future<void> Function();
// 앱 lib/features/auto_track/application/traced_compute.dart 가 씀 (flutter/foundation 과 같은 모양)
typedef ComputeCallback<M, R> = FutureOr<R> Function(M message);

const bool kIsWeb = false;
const bool kDebugMode = bool.fromEnvironment('aot.debug', defaultValue: true);
const bool kReleaseMode = false;

class _Immutable { const _Immutable(); }
const _Immutable immutable = _Immutable();
class _Visible { const _Visible(); }
const _Visible visibleForTesting = _Visible();

void debugPrint(String? message, {int? wrapWidth}) => print(message);

bool listEquals<T>(List<T>? a, List<T>? b) {
  if (a == null) return b == null;
  if (b == null || a.length != b.length) return false;
  if (identical(a, b)) return true;
  for (int index = 0; index < a.length; index += 1) {
    if (a[index] != b[index]) return false;
  }
  return true;
}

double clampDouble(double x, double min, double max) =>
    x < min ? min : (x > max ? max : (x.isNaN ? max : x));

// compute 콜백별 누적 시간 (ms)
final Map<Object, int> computeMillisecondsByCallback = <Object, int>{};
final Map<Object, int> computeCallCountByCallback = <Object, int>{};

// 함수별 계측 누적 (µs, 계측 빌드만 채움). isolate 안 값은 compute 가 가져와 합침
final Map<String, int> profMicros = <String, int>{};
final Map<String, int> profCalls = <String, int>{};
void profAdd(String key, Stopwatch watch) {
  profMicros[key] = (profMicros[key] ?? 0) + watch.elapsedMicroseconds;
  profCalls[key] = (profCalls[key] ?? 0) + 1;
}

Future<R> compute<M, R>(FutureOr<R> Function(M) callback, M message, {String? debugLabel}) async {
  final Stopwatch watch = Stopwatch()..start();
  final (R, Map<String, int>, Map<String, int>) output = await Isolate.run(() async {
    profMicros.clear();
    profCalls.clear();
    final R value = await callback(message);
    return (value, Map<String, int>.of(profMicros), Map<String, int>.of(profCalls));
  });
  final R result = output.$1;
  output.$2.forEach((String k, int v) => profMicros[k] = (profMicros[k] ?? 0) + v);
  output.$3.forEach((String k, int v) => profCalls[k] = (profCalls[k] ?? 0) + v);
  computeMillisecondsByCallback[callback] = (computeMillisecondsByCallback[callback] ?? 0) + watch.elapsedMilliseconds;
  computeCallCountByCallback[callback] = (computeCallCountByCallback[callback] ?? 0) + 1;
  return result;
}

// 앱 memory_budget_controller.dart 가 쓰는 flutter ValueNotifier 대체 (구독 없음)
class ValueNotifier<T> {
  ValueNotifier(this.value);
  T value;
  void addListener(void Function() listener) {}
  void removeListener(void Function() listener) {}
  void dispose() {}
}
