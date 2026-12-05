import 'dart:math' as math;

/// 작업 한 종류의 누적: 횟수, 항목 수(프레임 장수 등), 총·최대 시간(마이크로초)
class _WorkTotals {
  int count = 0;
  int itemCount = 0;
  int totalMicroseconds = 0;
  int maximumMicroseconds = 0;

  void add(int elapsedMicroseconds, int items) {
    count++;
    itemCount += items;
    totalMicroseconds += elapsedMicroseconds;
    maximumMicroseconds = math.max(maximumMicroseconds, elapsedMicroseconds);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'count': count,
    'items': itemCount,
    'totalMs': totalMicroseconds / Duration.microsecondsPerMillisecond,
    'averageMs': count == 0
        ? 0
        : totalMicroseconds / count / Duration.microsecondsPerMillisecond,
    'maximumMs': maximumMicroseconds / Duration.microsecondsPerMillisecond,
  };
}

/// 분석 한 번의 단계 내부 지표: 작업 종류별(전체·단계별) 시간, 네이티브 프레임 읽기 묶음 목록, 횟수
/// 묶음 목록은 상한까지만 (넘은 수는 droppedBatchCount)
class AnalysisWorkMetrics {
  // 네이티브 프레임 읽기 묶음 기록 상한 (긴 영상에서 기록이 너무 커지지 않게)
  static const int maximumFrameReadBatches = 4000;
  // 네이티브 프레임 읽기 작업 이름 (encoded_frame_cache.dart 와 같은 값): 썸네일 경로, 순차 디코더 (#197)
  static const String nativeFrameReadWorkName = 'nativeFrameRead';
  static const String sequentialFrameReadWorkName = 'sequentialFrameRead';
  // 순차 디코더 > 썸네일 경로 대체 횟수 이름 (sequential_decoder_swing_source.dart 와 같은 값)
  static const String sequentialFallbackCounterName =
      'sequentialDecoderFallback';
  // 순차 디코더 실패 뒤 세션 재생성·재시도 횟수 이름 (sequential_decoder_swing_source.dart 와 같은 값, #218)
  static const String sequentialRecreateCounterName =
      'sequentialDecoderRecreate';
  // 순차 디코더로 받은 프레임 수 이름 (sequential_frame_pixel_store.dart 와 같은 값)
  static const String sequentialDecodedFrameCounterName =
      'sequentialDecodedFrames';
  // 캐시 적중 횟수 이름 (encoded_frame_cache.dart 와 같은 값)
  static const String frameCacheHitCounterName = 'frameCacheHit';

  final Map<String, _WorkTotals> _totalsByWork = <String, _WorkTotals>{};
  final Map<String, Map<String, _WorkTotals>> _totalsByStage =
      <String, Map<String, _WorkTotals>>{};
  final Map<String, int> _counts = <String, int>{};
  final List<List<num>> _frameReadBatches = <List<num>>[];
  int droppedBatchCount = 0;

  /// 작업 1건: 전체·지금 단계 누적, 네이티브 읽기면 묶음 목록에도 [경과ms, 소요ms, 장수]
  void addWork({
    required String workName,
    required String stageName,
    required int elapsedMicroseconds,
    required int itemCount,
    required int sessionElapsedMilliseconds,
  }) {
    (_totalsByWork[workName] ??= _WorkTotals()).add(
      elapsedMicroseconds,
      itemCount,
    );
    ((_totalsByStage[stageName] ??= <String, _WorkTotals>{})[workName] ??=
            _WorkTotals())
        .add(elapsedMicroseconds, itemCount);
    if (workName != nativeFrameReadWorkName &&
        workName != sequentialFrameReadWorkName) {
      return;
    }
    if (_frameReadBatches.length >= maximumFrameReadBatches) {
      droppedBatchCount++;
      return;
    }
    _frameReadBatches.add(<num>[
      sessionElapsedMilliseconds,
      elapsedMicroseconds / Duration.microsecondsPerMillisecond,
      itemCount,
    ]);
  }

  void addCount(String counterName, int amount) =>
      _counts[counterName] = (_counts[counterName] ?? 0) + amount;

  /// 캐시 적중률 = 재사용 프레임 / (재사용 + 네이티브로 읽은 프레임), 읽은 적 없으면 null
  double? get frameCacheHitRate {
    final int hitCount = _counts[frameCacheHitCounterName] ?? 0;
    final int fetchedCount =
        (_totalsByWork[nativeFrameReadWorkName]?.itemCount ?? 0) +
        (_totalsByWork[sequentialFrameReadWorkName]?.itemCount ?? 0);
    final int requestedCount = hitCount + fetchedCount;
    return requestedCount == 0 ? null : hitCount / requestedCount;
  }

  /// 프레임 읽기 기록이 하나라도 있는지 (네이티브·순차 읽기, 순차 디코더 프레임·대체 횟수)
  bool get hasFrameReadRecord =>
      _totalsByWork.containsKey(nativeFrameReadWorkName) ||
      _totalsByWork.containsKey(sequentialFrameReadWorkName) ||
      _counts.containsKey(sequentialDecodedFrameCounterName) ||
      _counts.containsKey(sequentialFallbackCounterName);

  /// 프레임 읽기 경로 요약 (#197): 순차 디코더 사용 여부, 경로별 프레임당 ms, 대체 횟수, 재생성 횟수(#218)
  /// isSequentialDecoderUsed: true 사용, false 썸네일 경로만, null 미기록 (프레임 읽기 기록 없음)
  Map<String, Object?> get frameReaderSummary {
    double? millisecondsPerFrameOf(String workName) {
      final _WorkTotals? totals = _totalsByWork[workName];
      if (totals == null || totals.itemCount == 0) return null;
      return totals.totalMicroseconds /
          totals.itemCount /
          Duration.microsecondsPerMillisecond;
    }

    return <String, Object?>{
      'isSequentialDecoderUsed': hasFrameReadRecord
          ? (_counts[sequentialDecodedFrameCounterName] ?? 0) > 0
          : null,
      'sequentialMsPerFrame': millisecondsPerFrameOf(
        sequentialFrameReadWorkName,
      ),
      'thumbnailMsPerFrame': millisecondsPerFrameOf(nativeFrameReadWorkName),
      'fallbackCount': _counts[sequentialFallbackCounterName] ?? 0,
      'sequentialDecoderRecreateCount':
          _counts[sequentialRecreateCounterName] ?? 0,
    };
  }

  /// 실시간 전송용 짧은 요약: 작업 종류별 누적만
  Map<String, Object?> toSummaryJson() => <String, Object?>{
    'work': <String, Object?>{
      for (final MapEntry<String, _WorkTotals> work in _totalsByWork.entries)
        work.key: work.value.toJson(),
    },
    'counts': Map<String, int>.of(_counts),
    'frameCacheHitRate': frameCacheHitRate,
    'frameReader': frameReaderSummary,
  };

  /// 묶음 전체: 요약 + 단계별 누적 + 네이티브 읽기 묶음 목록
  Map<String, Object?> toJson() => <String, Object?>{
    ...toSummaryJson(),
    'workByStage': <String, Object?>{
      for (final MapEntry<String, Map<String, _WorkTotals>> stage
          in _totalsByStage.entries)
        stage.key: <String, Object?>{
          for (final MapEntry<String, _WorkTotals> work in stage.value.entries)
            work.key: work.value.toJson(),
        },
    },
    // 각 행: [분석 시작 뒤 ms, 소요 ms, 장수]
    'frameReadBatches': _frameReadBatches,
    'droppedFrameReadBatches': droppedBatchCount,
  };
}
