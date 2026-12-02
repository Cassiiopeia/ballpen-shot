import 'dart:typed_data';

import 'gray_frame.dart';
import 'gray_image_operations.dart';
import 'moving_blob_detector.dart';

/// 프레임별 3x3 흐림과 움직이는 물체 계산을 한 번만 하도록 보관
class FrameBlobCache {
  FrameBlobCache(this._frames);

  final List<GrayFrame> _frames;
  final Map<int, Uint8List> _blurredByFrame = <int, Uint8List>{};
  final Map<int, List<MovingBlob>> _blobsByFrame = <int, List<MovingBlob>>{};
  double? _cachedThreshold;

  Uint8List _blurred(int frameIndex) =>
      _blurredByFrame.putIfAbsent(frameIndex, () {
        final GrayFrame frame = _frames[frameIndex];
        return GrayImageOperations.blurThreeByThree(
          frame.pixels,
          frame.width,
          frame.height,
        );
      });

  /// 구간에서 처음 요청된 프레임 쌍의 노이즈로 차이 문턱 결정
  double estimateThreshold(int frameIndex) =>
      _cachedThreshold ??= MovingBlobDetector.estimateThreshold(
        _blurred(frameIndex),
        _blurred(frameIndex + 1),
      );

  List<MovingBlob> detect(int frameIndex, double threshold) =>
      _blobsByFrame.putIfAbsent(frameIndex, () {
        final GrayFrame frame = _frames[frameIndex];
        return MovingBlobDetector.detect(
          previousBlurred: _blurred(frameIndex - 1),
          currentBlurred: _blurred(frameIndex),
          nextBlurred: _blurred(frameIndex + 1),
          width: frame.width,
          height: frame.height,
          threshold: threshold,
        );
      });
}
