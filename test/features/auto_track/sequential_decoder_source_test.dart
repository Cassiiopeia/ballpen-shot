import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/data/encoded_frame_decoder.dart';
import 'package:ballpen_shot/features/auto_track/data/native_sequential_frame_reader.dart';
import 'package:ballpen_shot/features/auto_track/data/region_plane_converter.dart';
import 'package:ballpen_shot/features/auto_track/data/sequential_decoder_swing_source.dart';
import 'package:ballpen_shot/features/auto_track/data/sequential_frame_pixel_store.dart';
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
    '큰 영역을 여러 장 읽어도 채널 응답 하나는 16MiB 이하로 나눠 받고, 순서·값은 같으며 동시 읽기가 섞이지 않음 (#375)':
        () async {
          // 현장 종료 때 영역 906x1080(1080p), 4K 원본 영역 1800x2160 (RGB 장당 약 11.1MiB, 응답당 1장)
          for (final (
                int outputWidth,
                int outputHeight,
                int regionWidth,
                int regionHeight,
              )
              shape
              in <(int, int, int, int)>[
                (1920, 1080, 906, 1080),
                (3840, 2160, 1800, 2160),
              ]) {
            final List<({int left, List<int> frames, int replyBytes})> calls =
                installSizedNative();
            final SequentialFramePixelStore store = SequentialFramePixelStore(
              const NativeSequentialFrameReader('/videos/swing.mp4'),
            );
            SequentialFrameRequest requestAt(int left) => (
              cacheKey: 'rgb:$left',
              outputWidth: shape.$1,
              outputHeight: shape.$2,
              pixelFormat: NativeFramePixelFormat.rgb,
              cropRegion: PixelRegion(
                left: left,
                top: 0,
                width: shape.$3,
                height: shape.$4,
              ),
              batchFrames: 12,
              storedBytes: 16 * 1024 * 1024,
              maximumDecoderSessionCount: 2,
            );
            final List<int> firstFrames = List<int>.generate(13, (int i) => i);
            final List<int> secondFrames = List<int>.generate(
              7,
              (int i) => 30 + i,
            );
            final results = await Future.wait(
              <Future<({SequentialFrameShape shape, List<Uint8List> pixels})>>[
                store.read(requestAt(0), firstFrames, syntheticVideoInfo),
                store.read(requestAt(2), secondFrames, syntheticVideoInfo),
              ],
            );
            expect(
              calls.map((call) => call.replyBytes),
              everyElement(lessThanOrEqualTo(16 * 1024 * 1024)),
            );
            expect(
              results[0].pixels.map((Uint8List p) => p.first),
              firstFrames,
            );
            expect(
              results[1].pixels.map((Uint8List p) => p.first),
              secondFrames,
            );
            // 앞 읽기의 나눈 호출이 모두 끝난 뒤 다음 읽기 (디코더가 왕복 이동하지 않게)
            expect(calls.expand((call) => call.frames), <int>[
              ...firstFrames,
              ...secondFrames,
            ]);
          }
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
    '네이티브 실패가 재시도에도 이어지면 그 영상은 썸네일 경로로 대체하고 재생성 1회·대체 1회·순차 프레임당 시간을 지표에 남김':
        () async {
          final MetricsTraceListener listener = MetricsTraceListener();
          AnalysisTrace.listener = listener;
          addTearDown(() => AnalysisTrace.listener = null);
          final List<Map<Object?, Object?>> calls = installFakeSequentialNative(
            shouldFail: true,
          );
          final CountingThumbnailSource thumbnailSource =
              CountingThumbnailSource();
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
          // 첫 시도 + 재생성 재시도 1회, 대체 뒤에는 네이티브 호출 없음
          expect(calls, hasLength(2));
          expect(thumbnailSource.grayReadCount, 2);
          expect(listener.metrics.frameReaderSummary['fallbackCount'], 1);
          expect(
            listener
                .metrics
                .frameReaderSummary['sequentialDecoderRecreateCount'],
            1,
          );
          expect(
            listener.metrics.frameReaderSummary['isSequentialDecoderUsed'],
            isFalse,
          );
          installFakeSequentialNative();
          await createSequentialSource(
            CountingThumbnailSource(),
          ).readGrayFrames(<int>[1, 2, 3, 4], syntheticVideoInfo);
          final Map<String, Object?> summary =
              listener.metrics.frameReaderSummary;
          expect(summary['isSequentialDecoderUsed'], isTrue);
          expect(summary['sequentialMsPerFrame'], isA<double>());
        },
    'Interrupted 1회 뒤 재생성 재시도가 성공하면 대체 0·재생성 1이고 프레임은 순차 디코더 값 그대로': () async {
      final MetricsTraceListener listener = MetricsTraceListener();
      AnalysisTrace.listener = listener;
      addTearDown(() => AnalysisTrace.listener = null);
      final List<Map<Object?, Object?>> calls = installFakeSequentialNative(
        failingCallCount: 1,
        failureMessage: 'readerFailed("Operation Interrupted")',
      );
      final CountingThumbnailSource thumbnailSource = CountingThumbnailSource();
      final SequentialDecoderSwingSource source = createSequentialSource(
        thumbnailSource,
      );
      final List<GrayFrame> frames = await source.readGrayFrames(<int>[
        4,
        5,
      ], syntheticVideoInfo);
      expect(calls, hasLength(2));
      expect(thumbnailSource.grayReadCount, 0);
      expect(source.isSequentialDecoderDisabled, isFalse);
      expect(
        frames[1].pixels,
        EncodedFrameDecoder.toGrayFrame((
          width: syntheticFrameWidth,
          height: syntheticFrameHeight,
          pixels: syntheticRgbaOf(5),
        ), 5 / 30).pixels,
      );
      final Map<String, Object?> summary = listener.metrics.frameReaderSummary;
      expect(summary['fallbackCount'], 0);
      expect(summary['sequentialDecoderRecreateCount'], 1);
    },
    '앱이 뒤에 있는 동안 재시도도 실패하면 대체하지 않고 그동안만 썸네일 경로, 앞 화면 복귀 뒤 다음 요청에서 디코더 재생성':
        () async {
          final MetricsTraceListener listener = MetricsTraceListener();
          AnalysisTrace.listener = listener;
          addTearDown(() => AnalysisTrace.listener = null);
          final List<Map<Object?, Object?>> failingCalls =
              installFakeSequentialNative(
                shouldFail: true,
                failureMessage: 'readerFailed("Operation Interrupted")',
              );
          bool isAppInForeground = false;
          final CountingThumbnailSource thumbnailSource =
              CountingThumbnailSource();
          final SequentialDecoderSwingSource source = createSequentialSource(
            thumbnailSource,
            isAppInForeground: () => isAppInForeground,
          );
          await source.readGrayFrames(<int>[1], syntheticVideoInfo);
          await source.readGrayFrames(<int>[2], syntheticVideoInfo);
          expect(source.isPausedWhileInBackground, isTrue);
          expect(source.isSequentialDecoderDisabled, isFalse);
          // 일시 정지 중에는 네이티브를 다시 부르지 않음
          expect(failingCalls, hasLength(2));
          expect(thumbnailSource.grayReadCount, 2);

          final List<Map<Object?, Object?>> calls =
              installFakeSequentialNative();
          isAppInForeground = true;
          await source.readGrayFrames(<int>[3], syntheticVideoInfo);
          expect(calls, hasLength(1));
          expect(source.isPausedWhileInBackground, isFalse);
          expect(thumbnailSource.grayReadCount, 2);
          expect(listener.metrics.frameReaderSummary['fallbackCount'], 0);
        },
  });
}
