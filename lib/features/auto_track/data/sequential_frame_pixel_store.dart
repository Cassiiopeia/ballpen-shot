import 'dart:collection';
import 'dart:math' as math;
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

/// 순차 디코더 화소 보관 (#197): 요청 모양(형식·크기·영역)별 캐시, 없는 프레임은 묶어 네이티브 호출 (응답 바이트 상한으로 나눔)
/// 같은 프레임 = 같은 화소라 다시 읽는 프레임은 디코드하지 않음, 모양 캐시는 최근 사용 순 상한
class SequentialFramePixelStore {
  SequentialFramePixelStore(this.frameReader);

  // 계측 이름: 순차 디코더로 받은 프레임 수 (실패한 호출 제외, analysis_work_metrics.dart 와 같은 값)
  static const String decodedFrameCounterName = 'sequentialDecodedFrames';
  // 동시에 두는 요청 모양 캐시 수 (넘으면 오래 안 쓴 모양부터 버림)
  static const int maximumCacheCount = 4;
  // 채널 응답 1개의 화소 바이트 상한: Android 는 응답이 자바 힙(저사양 256MB)에서 약 5배까지 불어남 (#375)
  static const int maximumReplyBytes = 16 * 1024 * 1024;

  final NativeSequentialFrameReader frameReader;
  // 요청 모양 키 > 화소 캐시 (삽입 순 = 최근 사용 순)
  final LinkedHashMap<String, EncodedFrameCache> _frameCacheByKey =
      LinkedHashMap<String, EncodedFrameCache>();
  final Map<String, SequentialFrameShape> _frameShapeByKey =
      <String, SequentialFrameShape>{};
  bool _hasNotedSequentialUse = false;
  // 마지막 묶음 읽기가 끝나는 시점: 나눈 호출 사이에 다른 읽기가 끼면 디코더가 왕복 이동
  Future<void> _previousFetch = Future<void>.value();

  /// 곧 읽을 프레임 예고 (같은 모양으로 읽을 때 묶음에 포함)
  void plan(SequentialFrameRequest request, List<int> frameIndices) =>
      _cacheOf(request).plan(frameIndices);

  /// 프레임 번호 목록 > 모양과 요청 순서 화소 (실패는 SequentialFrameReadException)
  Future<({SequentialFrameShape shape, List<Uint8List> pixels})> read(
    SequentialFrameRequest request,
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    final List<Uint8List> pixels = await _cacheOf(request).read(
      frameIndices,
      (List<int> batch) => _fetchInOrder(request, batch, videoInfo),
    );
    return (shape: _frameShapeByKey[request.cacheKey]!, pixels: pixels);
  }

  /// 앞 묶음 읽기가 끝난 뒤 시작 (앞 읽기의 실패는 그쪽에 전달되고 다음 읽기는 진행)
  Future<List<Uint8List>> _fetchInOrder(
    SequentialFrameRequest request,
    List<int> batch,
    SwingVideoInfo videoInfo,
  ) {
    final Future<List<Uint8List>> fetching = _previousFetch.then(
      (_) => _fetchSplit(request, batch, videoInfo),
    );
    _previousFetch = fetching.then<void>((_) {}, onError: (Object _) {});
    return fetching;
  }

  /// 묶음 > 응답 바이트 상한 단위로 나눠 차례로 읽어 이어 붙임 (같은 프레임 순서, 같은 화소)
  Future<List<Uint8List>> _fetchSplit(
    SequentialFrameRequest request,
    List<int> batch,
    SwingVideoInfo videoInfo,
  ) async {
    final int framesPerReply = _framesPerReplyOf(request);
    final List<Uint8List> frames = <Uint8List>[];
    for (int start = 0; start < batch.length; start += framesPerReply) {
      final NativeFrameBatch frameBatch = await frameReader.readFrames(
        timestamps: batch
            .sublist(start, math.min(start + framesPerReply, batch.length))
            .map(videoInfo.frameMidpointTimeOf)
            .toList(),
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
      frames.addAll(frameBatch.frames);
    }
    return frames;
  }

  /// 응답 1개에 담는 프레임 수 (최소 1장). 영역이 목표 크기를 벗어나면 네이티브가 전체 화면을 보냄
  int _framesPerReplyOf(SequentialFrameRequest request) {
    final PixelRegion? crop = request.cropRegion;
    final bool isCropInside =
        crop != null &&
        crop.left >= 0 &&
        crop.top >= 0 &&
        crop.left + crop.width <= request.outputWidth &&
        crop.top + crop.height <= request.outputHeight;
    final int framePixels = isCropInside
        ? crop.width * crop.height
        : request.outputWidth * request.outputHeight;
    return math.max(
      1,
      maximumReplyBytes ~/ (framePixels * request.pixelFormat.bytesPerPixel),
    );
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
