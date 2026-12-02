import 'dart:math' as math;
import 'dart:typed_data';

import 'gray_frame.dart';
import 'gray_image_operations.dart';
import 'moving_blob_detector.dart';

/// 창 안 공 찾기: 예측 위치 주변 사각 창만 3프레임 차분 > 주변보다 밝은 작은 물체만 남김
/// 전체 프레임은 보지 않음 (계산량이 창 크기에 비례)
abstract final class WindowBallFinder {
  // 물체 중심이 창 중앙값 밝기보다 밝아야 하는 최소 차이 (회색 단계): 어두운 배경의 흔들림 제외
  static const double minimumContrast = 8;
  // 3x3 흐림을 쓸 수 있는 창 한 변 최소 길이 (화소)
  static const int minimumWindowSide = 3;

  /// frameIndex의 앞·뒤 프레임이 있어야 함. 반환 좌표는 프레임 전체 기준
  static List<MovingBlob> find({
    required List<GrayFrame> frames,
    required int frameIndex,
    required double centerX,
    required double centerY,
    required double radius,
    required double threshold,
  }) {
    final GrayFrame frame = frames[frameIndex];
    final int left = math.max(0, (centerX - radius).floor());
    final int top = math.max(0, (centerY - radius).floor());
    final int right = math.min(frame.width, (centerX + radius).ceil() + 1);
    final int bottom = math.min(frame.height, (centerY + radius).ceil() + 1);
    final int width = right - left;
    final int height = bottom - top;
    if (width < minimumWindowSide || height < minimumWindowSide) {
      return const <MovingBlob>[];
    }
    Uint8List blurredWindow(GrayFrame source) =>
        GrayImageOperations.blurThreeByThree(
          _cropWindow(source, left, top, width, height),
          width,
          height,
        );
    final Uint8List currentBlurred = blurredWindow(frame);
    final double backgroundBrightness = _findMedianBrightness(currentBlurred);
    final List<MovingBlob> blobs = MovingBlobDetector.detect(
      previousBlurred: blurredWindow(frames[frameIndex - 1]),
      currentBlurred: currentBlurred,
      nextBlurred: blurredWindow(frames[frameIndex + 1]),
      width: width,
      height: height,
      threshold: threshold,
    );
    return <MovingBlob>[
      for (final MovingBlob blob in blobs)
        if (blob.isBrighter &&
            _findPeakBrightnessAround(currentBlurred, width, height, blob) >=
                backgroundBrightness + minimumContrast)
          MovingBlob(
            centerX: blob.centerX + left,
            centerY: blob.centerY + top,
            area: blob.area,
            isBrighter: blob.isBrighter,
            axisX: blob.axisX,
            axisY: blob.axisY,
            length: blob.length,
            width: blob.width,
          ),
    ];
  }

  static Uint8List _cropWindow(
    GrayFrame frame,
    int left,
    int top,
    int width,
    int height,
  ) {
    final Uint8List cropped = Uint8List(width * height);
    for (int row = 0; row < height; row++) {
      final int sourceStart = (top + row) * frame.width + left;
      cropped.setRange(
        row * width,
        (row + 1) * width,
        frame.pixels,
        sourceStart,
      );
    }
    return cropped;
  }

  /// 창 밝기 중앙값 (256칸 히스토그램)
  static double _findMedianBrightness(Uint8List pixels) {
    final List<int> histogram = List<int>.filled(256, 0);
    for (final int brightness in pixels) {
      histogram[brightness]++;
    }
    int cumulativeCount = 0;
    for (int brightness = 0; brightness < 256; brightness++) {
      cumulativeCount += histogram[brightness];
      if (cumulativeCount * 2 >= pixels.length) return brightness.toDouble();
    }
    return 255;
  }

  /// 물체 중심 3x3 안 가장 밝은 값
  static int _findPeakBrightnessAround(
    Uint8List pixels,
    int width,
    int height,
    MovingBlob blob,
  ) {
    final int centerColumn = blob.centerX.round();
    final int centerRow = blob.centerY.round();
    int peakBrightness = 0;
    for (
      int row = math.max(0, centerRow - 1);
      row <= math.min(height - 1, centerRow + 1);
      row++
    ) {
      for (
        int column = math.max(0, centerColumn - 1);
        column <= math.min(width - 1, centerColumn + 1);
        column++
      ) {
        peakBrightness = math.max(peakBrightness, pixels[row * width + column]);
      }
    }
    return peakBrightness;
  }
}
