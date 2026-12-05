import 'package:ballpen_shot/features/auto_track/data/encoded_frame_decoder.dart';
import 'package:ballpen_shot/features/auto_track/data/region_plane_converter.dart';
import 'package:ballpen_shot/features/auto_track/data/sequential_decoder_swing_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'sequential_decoder_fakes.dart';

/// #197 순차 디코더 소스: 썸네일 경로와 같은 변환 결과, 캐시 재사용, 실패 시 대체와 계측
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testRows('순차 디코더 소스: 프레임 값 일치, 캐시, 썸네일 대체', <String, Future<void> Function()>{
    '회색·영역·컬러 영역이 같은 화면의 썸네일 경로 변환과 화소까지 같고, 다시 읽으면 네이티브 호출 없음': () async {
      final List<Map<Object?, Object?>> calls = installFakeSequentialNative();
      final SequentialDecoderSwingSource source = createSequentialSource(
        CountingThumbnailSource(),
      );
      const PixelRegion region = PixelRegion(
        left: 3,
        top: 5,
        width: 4,
        height: 6,
      );
      final List<GrayFrame> grayFrames = await source.readGrayFrames(<int>[
        4,
        5,
      ], syntheticVideoInfo);
      final List<RegionFrame> regionFrames = await source.readRegionFrames(
        <int>[4],
        syntheticVideoInfo,
        region,
      );
      final List<RgbPlane> colorFrames = await source.readColorRegionFrames(
        <int>[5],
        syntheticVideoInfo,
        region,
      );
      final GrayFrame thumbnailGray = EncodedFrameDecoder.toGrayFrame((
        width: syntheticFrameWidth,
        height: syntheticFrameHeight,
        pixels: syntheticRgbaOf(5),
      ), 5 / 30);
      expect(grayFrames[1].pixels, thumbnailGray.pixels);
      expect(grayFrames[1].timeSeconds, thumbnailGray.timeSeconds);
      final RegionFrame thumbnailRegion = RegionPlaneConverter.cut(
        pixels: syntheticRgbaOf(4),
        imageWidth: syntheticFrameWidth,
        bytesPerPixel: 4,
        region: region,
        timeSeconds: 4 / 30,
      );
      expect(
        regionFrames.single.brightness.pixels,
        thumbnailRegion.brightness.pixels,
      );
      expect(regionFrames.single.blue.pixels, thumbnailRegion.blue.pixels);
      final RgbPlane thumbnailColor = RegionPlaneConverter.cutColor(
        pixels: syntheticRgbaOf(5),
        imageWidth: syntheticFrameWidth,
        bytesPerPixel: 4,
        region: region,
      );
      expect(colorFrames.single.rgb, thumbnailColor.rgb);
      expect(
        (colorFrames.single.left, colorFrames.single.top),
        (region.left, region.top),
      );
      // 요청 시각 = 프레임 표시 구간 가운데 (썸네일 경로와 같은 식)
      expect(calls.first['timestampsMicroseconds'], <int>[150000, 183333]);
      final int callCount = calls.length;
      await source.readGrayFrames(<int>[5, 4], syntheticVideoInfo);
      expect(calls, hasLength(callCount));
    },
    '영역이 화면 밖이면 자르지 않은 전체를 받아 썸네일 경로 자르기와 같은 결과(밖은 같은 범위 오류)': () async {
      installFakeSequentialNative();
      final SequentialDecoderSwingSource source = createSequentialSource(
        CountingThumbnailSource(),
      );
      const PixelRegion overflowingRegion = PixelRegion(
        left: 10,
        top: 0,
        width: 6,
        height: 4,
      );
      final List<RgbPlane> colorFrames = await source.readColorRegionFrames(
        <int>[1],
        syntheticVideoInfo,
        overflowingRegion,
      );
      expect(
        colorFrames.single.rgb,
        RegionPlaneConverter.cutColor(
          pixels: syntheticRgbaOf(1),
          imageWidth: syntheticFrameWidth,
          bytesPerPixel: 4,
          region: overflowingRegion,
        ).rgb,
      );
      await expectLater(
        source.readColorRegionFrames(
          <int>[1],
          syntheticVideoInfo,
          const PixelRegion(left: 0, top: 18, width: 4, height: 4),
        ),
        throwsRangeError,
      );
      expect(source.isSequentialDecoderDisabled, isFalse);
    },
    '네이티브 실패면 그 영상은 썸네일 경로로 대체하고 대체 1회·순차 프레임당 시간을 지표에 남김': () async {
      final MetricsTraceListener listener = MetricsTraceListener();
      AnalysisTrace.listener = listener;
      addTearDown(() => AnalysisTrace.listener = null);
      final List<Map<Object?, Object?>> calls = installFakeSequentialNative(
        shouldFail: true,
      );
      final CountingThumbnailSource thumbnailSource = CountingThumbnailSource();
      final SequentialDecoderSwingSource source = createSequentialSource(
        thumbnailSource,
      );
      final List<GrayFrame> frames = await source.readGrayFrames(<int>[
        1,
        2,
      ], syntheticVideoInfo);
      await source.readGrayFrames(<int>[3], syntheticVideoInfo);
      expect(frames, hasLength(2));
      expect(source.isSequentialDecoderDisabled, isTrue);
      expect(calls, hasLength(1));
      expect(thumbnailSource.grayReadCount, 2);
      expect(listener.metrics.frameReaderSummary['fallbackCount'], 1);
      expect(
        listener.metrics.frameReaderSummary['isSequentialDecoderUsed'],
        isFalse,
      );
      installFakeSequentialNative();
      await createSequentialSource(
        CountingThumbnailSource(),
      ).readGrayFrames(<int>[1, 2, 3, 4], syntheticVideoInfo);
      final Map<String, Object?> summary = listener.metrics.frameReaderSummary;
      expect(summary['isSequentialDecoderUsed'], isTrue);
      expect(summary['sequentialMsPerFrame'], isA<double>());
    },
  });
}
