import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../domain/analysis_trace.dart';

/// 인코딩된 프레임 묶음 읽기 (프레임 번호 오름차순 > 같은 순서 결과)
typedef EncodedFrameFetch = Future<List<Uint8List>> Function(List<int> frames);

/// 같은 요청 모양 프레임 캐시 (#166, 순차 디코더 원시 화소도 사용): 예고된 프레임을 한 번의 네이티브 호출로 묶고, 다시 읽는 프레임은 디코드하지 않음
/// 네이티브 호출마다 파일 훑기·디코더 생성·앞 키프레임부터 디코드가 반복되므로 호출 수와 중복 디코드를 줄임 (같은 프레임 = 같은 바이트)
/// 보관은 최근 사용 순 바이트 상한, 예고는 아직 안 읽은 프레임만 기억
class EncodedFrameCache {
  EncodedFrameCache({
    required this.maximumBatchFrames,
    required this.maximumStoredBytes,
    this.readWorkName = thumbnailReadWorkName,
  });

  // 읽기 묶음 계측 이름: 썸네일 경로, 순차 디코더 (#197, analysis_work_metrics.dart 와 같은 값)
  static const String thumbnailReadWorkName = 'nativeFrameRead';
  static const String sequentialReadWorkName = 'sequentialFrameRead';

  // 네이티브 호출 한 번에 묶는 최대 프레임 수 (요청 + 예고된 뒤 프레임, 메모리 예산 등급이 바뀌면 다음 묶음부터 반영 #223)
  int maximumBatchFrames;
  // 보관 인코딩 바이트 상한 (넘으면 오래 안 쓴 프레임부터 버림, 줄어들면 다음 보관 때 정리)
  int maximumStoredBytes;
  // 네이티브 호출 1회 시간·장수를 남기는 계측 이름
  final String readWorkName;

  // 프레임 번호 > 인코딩 바이트 (삽입 순 = 최근 사용 순)
  final LinkedHashMap<int, Uint8List> _storedByFrame =
      LinkedHashMap<int, Uint8List>();
  // 읽는 중인 프레임 (겹친 요청이 같은 호출을 기다림)
  final Map<int, Future<Uint8List>> _pendingByFrame =
      <int, Future<Uint8List>>{};
  // 곧 읽을 예정인 프레임 (아직 보관·읽는 중 아님)
  final SplayTreeSet<int> _plannedFrames = SplayTreeSet<int>();
  int _storedBytes = 0;
  int nativeCallCount = 0;
  int fetchedFrameCount = 0;
  int reusedFrameCount = 0;

  /// 보관·예고 비우기 (분석 끝 자원 반환, 읽는 중이던 묶음은 끝나면 다시 보관되지만 소스와 함께 버려짐)
  void clear() {
    _storedByFrame.clear();
    _plannedFrames.clear();
    _storedBytes = 0;
  }

  /// 곧 읽을 프레임 예고 (보관·읽는 중인 프레임은 제외)
  void plan(Iterable<int> frames) {
    for (final int frame in frames) {
      if (!_storedByFrame.containsKey(frame) &&
          !_pendingByFrame.containsKey(frame)) {
        _plannedFrames.add(frame);
      }
    }
  }

  /// 프레임 번호 목록 > 인코딩 바이트 (요청 순서): 보관분 재사용 > 없는 것 + 예고된 뒤 프레임을 묶어 한 번 읽음
  Future<List<Uint8List>> read(
    List<int> frames,
    EncodedFrameFetch fetch,
  ) async {
    final List<int> missing = <int>{
      for (final int frame in frames)
        if (!_storedByFrame.containsKey(frame) &&
            !_pendingByFrame.containsKey(frame))
          frame,
    }.toList()..sort();
    if (missing.isNotEmpty) _startFetch(_batchOf(missing), fetch);
    // 기다리기 전에 전부 잡아 둠 (기다리는 동안 보관 상한으로 버려져도 결과 유지)
    final List<Future<Uint8List>> encodedFrames = <Future<Uint8List>>[];
    for (final int frame in frames) {
      final Uint8List? stored = _storedByFrame.remove(frame);
      if (stored != null) {
        // 최근 사용으로 다시 넣음
        _storedByFrame[frame] = stored;
        reusedFrameCount++;
        AnalysisTrace.counted('frameCacheHit');
        encodedFrames.add(Future<Uint8List>.value(stored));
      } else {
        encodedFrames.add(_pendingByFrame[frame]!);
      }
    }
    return Future.wait(encodedFrames);
  }

  /// 없는 프레임 + 마지막 없는 프레임 뒤 예고된 프레임 (묶음 상한까지, 오름차순)
  List<int> _batchOf(List<int> missing) {
    final List<int> batch = List<int>.of(missing);
    for (final int planned in _plannedFrames.where(
      (int frame) => frame > missing.last,
    )) {
      if (batch.length >= maximumBatchFrames) break;
      if (!_pendingByFrame.containsKey(planned)) batch.add(planned);
    }
    return batch;
  }

  /// 묶음 한 번 읽기 시작: 끝나면 먼저 보관한 뒤 기다리는 쪽에 전달 (실패는 기다리는 쪽에 전달, 다음 요청은 다시 시도)
  void _startFetch(List<int> batch, EncodedFrameFetch fetch) {
    _plannedFrames.removeAll(batch);
    nativeCallCount++;
    // 네이티브 호출 1회 시간·장수는 분석 계측에 남김
    final Future<List<Uint8List>> fetching = AnalysisTrace.timeWork(
      readWorkName,
      () => fetch(batch),
      itemCount: batch.length,
    );
    final Future<List<Uint8List>> fetched = fetching.then(
      (List<Uint8List> encodedFrames) {
        fetchedFrameCount += batch.length;
        for (final (int position, int frame) in batch.indexed) {
          _pendingByFrame.remove(frame);
          _store(frame, encodedFrames[position]);
        }
        return encodedFrames;
      },
      onError: (Object error, StackTrace stackTrace) {
        for (final int frame in batch) {
          _pendingByFrame.remove(frame);
        }
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    for (final (int position, int frame) in batch.indexed) {
      final Future<Uint8List> pending = fetched.then(
        (List<Uint8List> encodedFrames) => encodedFrames[position],
      );
      // 아무도 기다리지 않는 예고 프레임의 실패는 버림
      unawaited(pending.then<void>((_) {}, onError: (Object _) {}));
      _pendingByFrame[frame] = pending;
    }
  }

  /// 보관 (상한을 넘으면 오래 안 쓴 프레임부터 버림)
  void _store(int frame, Uint8List encodedFrame) {
    final Uint8List? replaced = _storedByFrame.remove(frame);
    if (replaced != null) _storedBytes -= replaced.lengthInBytes;
    _storedByFrame[frame] = encodedFrame;
    _storedBytes += encodedFrame.lengthInBytes;
    while (_storedBytes > maximumStoredBytes && _storedByFrame.length > 1) {
      final int oldest = _storedByFrame.keys.first;
      _storedBytes -= _storedByFrame.remove(oldest)!.lengthInBytes;
    }
  }
}
