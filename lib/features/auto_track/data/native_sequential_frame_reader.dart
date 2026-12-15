import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';

import '../domain/foot_roi_settings.dart';
import '../domain/region_frame.dart';

/// 네이티브가 넘기는 화소 형식: gray 1바이트(앱 밝기 가중치), rgb 3바이트
enum NativeFramePixelFormat {
  gray(1),
  rgb(3);

  const NativeFramePixelFormat(this.bytesPerPixel);

  final int bytesPerPixel;
}

/// 순차 디코더가 읽은 프레임: 표시 화면 크기, 영역을 잘랐는지(아니면 전체 화면), 요청 순서 화소
typedef NativeFrameBatch = ({
  int width,
  int height,
  bool isCropped,
  List<Uint8List> frames,
});

/// 순차 디코더 읽기 실패 (채널 없음·디코더 실패·응답 모양 어긋남): 받는 쪽은 썸네일 경로로 대체
/// isNativeDecoderFailure: 네이티브 디코더가 읽다 실패 (백그라운드 중단 등 일시 실패 가능, 네이티브는 그 세션을 버려 다음 요청에 새로 만듦)
class SequentialFrameReadException implements Exception {
  const SequentialFrameReadException(
    this.reason, {
    this.isNativeDecoderFailure = false,
  });

  final String reason;
  final bool isNativeDecoderFailure;

  @override
  String toString() => 'SequentialFrameReadException: $reason';
}

/// 네이티브 순차 디코더 채널 (#197): 영상 1개에 상주 디코더, 요청 시각의 프레임을 목표 크기 원시 화소로
/// 프레임 고르기·축소는 pro_video_editor 썸네일 경로와 같고 JPEG 왕복만 없음 (android VideoFrameReaderChannel.kt)
class NativeSequentialFrameReader {
  const NativeSequentialFrameReader(this.videoPath);

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.videoFrameReader,
  );
  static const String _readFramesMethod = 'readFrames';
  // iOS 디코더를 분석이 읽는 가장 큰 크기(긴 변)로 디코드: 4K 영상의 디코드·복사 비용 감소, 꺼짐이 기본 (--dart-define=BALLPEN_DECODE_AT_ANALYSIS_SIZE=true 로 시험)
  static const bool isDecodeAtAnalysisSizeEnabled = bool.fromEnvironment(
    'BALLPEN_DECODE_AT_ANALYSIS_SIZE',
  );
  static const String _releaseVideoMethod = 'releaseVideo';

  final String videoPath;

  /// 시각 목록 > 목표 크기(contain) 프레임 화소 (cropRegion 은 표시 화면 좌표, 화면 밖이면 자르지 않은 전체)
  /// maximumSessionCount: 네이티브가 이 수를 넘는 오래된 세션부터 닫음
  Future<NativeFrameBatch> readFrames({
    required List<Duration> timestamps,
    required int outputWidth,
    required int outputHeight,
    required NativeFramePixelFormat pixelFormat,
    PixelRegion? cropRegion,
    int? maximumSessionCount,
  }) async {
    final Map<Object?, Object?>? reply;
    try {
      reply = await _channel.invokeMapMethod<Object?, Object?>(
        _readFramesMethod,
        <String, Object?>{
          'videoPath': videoPath,
          'timestampsMicroseconds': <int>[
            for (final Duration timestamp in timestamps)
              timestamp.inMicroseconds,
          ],
          'outputWidth': outputWidth,
          'outputHeight': outputHeight,
          'pixelFormat': pixelFormat.name,
          if (isDecodeAtAnalysisSizeEnabled)
            'decodeLongSidePixels': FootRoiSettings.maximumSourceLongSidePixels,
          // 동시에 열어 둘 디코더 세션 수 (#223 메모리 예산 등급, 없으면 네이티브 기본 2)
          'maximumSessionCount': ?maximumSessionCount,
          if (cropRegion != null)
            'cropRegion': <String, int>{
              'left': cropRegion.left,
              'top': cropRegion.top,
              'width': cropRegion.width,
              'height': cropRegion.height,
            },
        },
      );
    } on PlatformException catch (error) {
      throw SequentialFrameReadException(
        '${error.code}: ${error.message}',
        isNativeDecoderFailure: true,
      );
    } on MissingPluginException {
      throw const SequentialFrameReadException('channel missing');
    }
    return _toFrameBatch(reply, timestamps.length, pixelFormat, cropRegion);
  }

  /// 상주 디코더 닫기 (실패는 무시, 네이티브도 쉬면 스스로 닫음)
  Future<void> releaseVideo() async {
    try {
      await _channel.invokeMethod<void>(_releaseVideoMethod, <String, Object?>{
        'videoPath': videoPath,
      });
    } on PlatformException {
      // 닫기 실패는 다음 읽기에 영향 없음
    } on MissingPluginException {
      // 채널이 없는 플랫폼은 닫을 것도 없음
    }
  }

  /// 응답 검사 (장수, 장마다 바이트 수) > 프레임 묶음
  NativeFrameBatch _toFrameBatch(
    Map<Object?, Object?>? reply,
    int requestedCount,
    NativeFramePixelFormat pixelFormat,
    PixelRegion? cropRegion,
  ) {
    if (reply case {
      'width': final int width,
      'height': final int height,
      'isCropped': final bool isCropped,
      'frames': final List<Object?> replyFrames,
    }) {
      final List<Uint8List> frames = replyFrames
          .whereType<Uint8List>()
          .toList();
      _checkFrameShape(
        frames,
        replyFrames.length,
        requestedCount,
        (isCropped ? cropRegion!.width * cropRegion.height : width * height) *
            pixelFormat.bytesPerPixel,
      );
      return (
        width: width,
        height: height,
        isCropped: isCropped,
        frames: frames,
      );
    }
    throw const SequentialFrameReadException('reply missing fields');
  }

  /// 장수와 장마다 바이트 수가 요청과 같은지 (다르면 실패)
  void _checkFrameShape(
    List<Uint8List> frames,
    int replyFrameCount,
    int requestedCount,
    int frameBytes,
  ) {
    if (frames.length != replyFrameCount ||
        frames.length != requestedCount ||
        frames.any((Uint8List frame) => frame.lengthInBytes != frameBytes)) {
      throw SequentialFrameReadException(
        'reply shape mismatch: ${frames.length}/$requestedCount frames',
      );
    }
  }
}
