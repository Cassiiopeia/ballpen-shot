import 'dart:collection';
import 'dart:typed_data';

import '../domain/analysis_trace.dart';
import '../domain/region_frame.dart';
import 'encoded_frame_cache.dart';
import 'native_sequential_frame_reader.dart';
import 'swing_frame_source.dart';

/// 순차 디코더 프레임 모양: 표시 화면 크기, 영역을 잘랐는지
typedef SequentialFrameShape = ({int width, int height, bool isCropped});

/// 순차 디코더 요청 모양 1개: 캐시 키, 목표 크기, 화소 형식, 영역, 묶음·보관 상한, 네이티브 세션 상한
typedef SequentialFrameRequest = ({
  String cacheKey,
  int outputWidth,
  int outputHeight,
  NativeFramePixelFormat pixelFormat,
  PixelRegion? cropRegion,
  int batchFrames,
  int storedBytes,
  int maximumDecoderSessionCount,
});

/// 순차 디코더 화소 보관 (#197): 요청 모양(형식·크기·영역)별 캐시, 없는 프레임은 묶어 한 번에 네이티브 호출
/// 같은 프레임 = 같은 화소라 다시 읽는 프레임은 디코드하지 않음, 모양 캐시는 최근 사용 순 상한
class SequentialFramePixelStore {
  SequentialFramePixelStore(this.frameReader);

  // 계측 이름: 순차 디코더로 받은 프레임 수 (실패한 호출 제외, analysis_work_metrics.dart 와 같은 값)
  static const String decodedFrameCounterName = 'sequentialDecodedFrames';
  // 동시에 두는 요청 모양 캐시 수 (넘으면 오래 안 쓴 모양부터 버림)
  static const int maximumCacheCount = 4;

  final NativeSequentialFrameReader frameReader;
  // 요청 모양 키 > 화소 캐시 (삽입 순 = 최근 사용 순)
  final LinkedHashMap<String, EncodedFrameCache> _frameCacheByKey =
      LinkedHashMap<String, EncodedFrameCache>();
  final Map<String, SequentialFrameShape> _frameShapeByKey =
      <String, SequentialFrameShape>{};
  bool _hasNotedSequentialUse = false;

  /// 곧 읽을 프레임 예고 (같은 모양으로 읽을 때 묶음에 포함)
  void plan(SequentialFrameRequest request, List<int> frameIndices) =>
      _cacheOf(request).plan(frameIndices);

  /// 프레임 번호 목록 > 모양과 요청 순서 화소 (실패는 SequentialFrameReadException)
  Future<({SequentialFrameShape shape, List<Uint8List> pixels})> read(
    SequentialFrameRequest request,
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    final List<Uint8List> pixels = await _cacheOf(request).read(frameIndices, (
      List<int> batch,
    ) async {
      final NativeFrameBatch frameBatch = await frameReader.readFrames(
        timestamps: batch.map(videoInfo.frameMidpointTimeOf).toList(),
        maximumSessionCount: request.maximumDecoderSessionCount,
        outputWidth: request.outputWidth,
        outputHeight: request.outputHeight,
        pixelFormat: request.pixelFormat,
        cropRegion: request.cropRegion,
      );
      _frameShapeByKey[request.cacheKey] = (
        width: frameBatch.width,
        height: frameBatch.height,
        isCropped: frameBatch.isCropped,
      );
      _noteSequentialUseOnce();
      AnalysisTrace.counted(decodedFrameCounterName, frameBatch.frames.length);
      return frameBatch.frames;
    });
    return (shape: _frameShapeByKey[request.cacheKey]!, pixels: pixels);
  }

  /// 보관 화소 모두 버림 (대체 전환 뒤, 분석 끝 자원 반환)
  void clear() {
    for (final EncodedFrameCache cache in _frameCacheByKey.values) {
      cache.clear();
    }
    _frameCacheByKey.clear();
  }

  /// 요청 모양 캐시 (없으면 만들고, 상한을 넘으면 오래 안 쓴 모양 캐시를 버림)
  EncodedFrameCache _cacheOf(SequentialFrameRequest request) {
    final EncodedFrameCache? existing = _frameCacheByKey.remove(
      request.cacheKey,
    );
    if (existing != null) {
      // 메모리 예산 등급 변경 반영 (#223, 묶음·보관 상한만, 화소는 같음)
      existing
        ..maximumBatchFrames = request.batchFrames
        ..maximumStoredBytes = request.storedBytes;
      return _frameCacheByKey[request.cacheKey] = existing;
    }
    while (_frameCacheByKey.length >= maximumCacheCount) {
      _frameCacheByKey.remove(_frameCacheByKey.keys.first);
    }
    return _frameCacheByKey[request.cacheKey] = EncodedFrameCache(
      maximumBatchFrames: request.batchFrames,
      maximumStoredBytes: request.storedBytes,
      readWorkName: EncodedFrameCache.sequentialReadWorkName,
    );
  }

  void _noteSequentialUseOnce() {
    if (_hasNotedSequentialUse) return;
    _hasNotedSequentialUse = true;
    AnalysisTrace.noted('${AnalysisTrace.frameReaderNotePrefix}sequential decoder');
  }
}
