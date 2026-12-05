import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/auto_track/data/decoded_frame_fitter.dart';
import 'package:ballpen_shot/features/auto_track/data/region_plane_converter.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import '../../support/table_test_runner.dart';

typedef _Size = ({int width, int height});

/// pro_video_editor 축소(contain) 결과 크기: 짧은 비율로 곱한 뒤 소수점 버림 (iOS·Android 플러그인 계산과 같음)
_Size _pluginContainSize(_Size video, _Size requested) {
  final double widthRatio = requested.width / video.width;
  final double heightRatio = requested.height / video.height;
  final double scale = widthRatio < heightRatio ? widthRatio : heightRatio;
  return (
    width: (video.width * scale).toInt(),
    height: (video.height * scale).toInt(),
  );
}

/// 화소마다 위치가 드러나는 RGBA 그림 (R = x, G = y, B = x+y, 251로 나눈 나머지)
RgbaImage _positionImage(_Size size) {
  final Uint8List pixels = Uint8List(
    size.width * size.height * DecodedFrameFitter.rgbaBytesPerPixel,
  );
  for (int y = 0; y < size.height; y++) {
    for (int x = 0; x < size.width; x++) {
      final int offset = (y * size.width + x) * 4;
      pixels[offset] = x % 251;
      pixels[offset + 1] = y % 251;
      pixels[offset + 2] = (x + y) % 251;
      pixels[offset + 3] = 255;
    }
  }
  return (width: size.width, height: size.height, pixels: pixels);
}

List<int> _pixelAt(RgbaImage image, int x, int y) {
  final int offset = (y * image.width + x) * 4;
  return image.pixels.sublist(offset, offset + 4);
}

/// 영상 해상도 > 플러그인 결과를 요청 크기로 맞춘 뒤 오른쪽 아래 모서리 영역 자르기 (#194)
void _expectFittedCornerCut(_Size video, _Size requested) {
  final _Size decoded = _pluginContainSize(video, requested);
  final RgbaImage source = _positionImage(decoded);
  final RgbaImage fitted = DecodedFrameFitter.fitRgba(
    source,
    requested.width,
    requested.height,
  );
  expect((width: fitted.width, height: fitted.height), requested);
  // 크기가 같으면 화소 그대로 (1080x1920 등 결과 불변)
  if (decoded == requested) {
    expect(identical(fitted.pixels, source.pixels), isTrue);
  }
  // 겹치는 칸은 원래 화소, 모자란 칸·줄은 가장자리 화소
  final int lastX = requested.width - 1, lastY = requested.height - 1;
  expect(_pixelAt(fitted, 0, 0), _pixelAt(source, 0, 0));
  expect(
    _pixelAt(fitted, lastX, lastY),
    _pixelAt(source, decoded.width - 1, decoded.height - 1),
  );
  // 모델 입력 영역이 화면 오른쪽 아래 끝에 닿아도 범위 안
  const int cornerPixels = 64;
  final RgbPlane corner = RegionPlaneConverter.cutColor(
    pixels: fitted.pixels,
    imageWidth: fitted.width,
    bytesPerPixel: DecodedFrameFitter.rgbaBytesPerPixel,
    region: PixelRegion(
      left: requested.width - cornerPixels,
      top: requested.height - cornerPixels,
      width: cornerPixels,
      height: cornerPixels,
    ),
  );
  expect(corner.rgb.length, cornerPixels * cornerPixels * 3);
}

void main() {
  // 영상 해상도 > 원본 해상도 요청 크기(긴 변 1920 상한), 분석 요청 크기(긴 변 640), 짝수 반올림
  const List<({_Size video, _Size source, _Size analysis})> resolutions =
      <({_Size video, _Size source, _Size analysis})>[
        (
          video: (width: 720, height: 1280),
          source: (width: 720, height: 1280),
          analysis: (width: 360, height: 640),
        ),
        (
          video: (width: 1080, height: 1920),
          source: (width: 1080, height: 1920),
          analysis: (width: 360, height: 640),
        ),
        (
          video: (width: 1280, height: 2276),
          source: (width: 1080, height: 1920),
          analysis: (width: 360, height: 640),
        ),
        (
          video: (width: 2160, height: 3840),
          source: (width: 1080, height: 1920),
          analysis: (width: 360, height: 640),
        ),
        (
          video: (width: 1920, height: 1080),
          source: (width: 1920, height: 1080),
          analysis: (width: 640, height: 360),
        ),
      ];

  testRows('풀린 프레임 크기 맞춤: 해상도별 원본·분석 크기, 큰 차이는 실패', <String, void Function()>{
    for (final row in resolutions) ...<String, void Function()>{
      '${row.video.width}x${row.video.height} 원본': () =>
          _expectFittedCornerCut(row.video, row.source),
      '${row.video.width}x${row.video.height} 분석': () =>
          _expectFittedCornerCut(row.video, row.analysis),
    },
    '1280x2276 원본은 플러그인이 1079x1920 으로 줌': () => expect(
      _pluginContainSize(
        (width: 1280, height: 2276),
        (width: 1080, height: 1920),
      ),
      (width: 1079, height: 1920),
    ),
    '3픽셀 이상 차이는 좌표 어긋남이라 실패': () => expect(
      () => DecodedFrameFitter.fitRgba(
        _positionImage((width: 1077, height: 1920)),
        1080,
        1920,
      ),
      throwsStateError,
    ),
  });
}
