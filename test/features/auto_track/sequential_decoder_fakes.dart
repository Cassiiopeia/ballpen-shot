/// #197 순차 디코더 소스 시험 대역: 합성 화면, 가짜 네이티브 채널, 썸네일 경로 대역, 계측 수집
library;

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/features/auto_track/data/native_sequential_frame_reader.dart';
import 'package:ballpen_shot/features/auto_track/data/sequential_decoder_swing_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_video_file_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier_table.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/field_feedback/application/analysis_work_metrics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// 합성 화면: 표시 크기 12x20, 30fps 영상
const int syntheticFrameWidth = 12;
const int syntheticFrameHeight = 20;
const SwingVideoInfo syntheticVideoInfo = SwingVideoInfo(
  framesPerSecond: 30,
  durationSeconds: 2,
  analysisWidth: syntheticFrameWidth,
  analysisHeight: syntheticFrameHeight,
);
const MethodChannel _channel = MethodChannel(
  NativeChannelNames.videoFrameReader,
);

/// 프레임 번호별 합성 RGBA (썸네일 경로가 JPEG 를 풀어 얻는 화면과 같은 값이라고 가정)
Uint8List syntheticRgbaOf(int frameIndex) => Uint8List.fromList(<int>[
  for (
    int pixel = 0;
    pixel < syntheticFrameWidth * syntheticFrameHeight;
    pixel++
  ) ...<int>[
    (pixel * 7 + frameIndex * 13) % 256,
    (pixel * 3 + frameIndex * 29) % 256,
    (pixel * 11 + frameIndex * 5) % 256,
    255,
  ],
]);

/// 네이티브 FramePixelPacker.kt 와 같은 규칙으로 합성 화면 포장 (회색 가중치, RGB 영역)
Uint8List _packLikeNative(
  Uint8List rgba,
  String pixelFormat,
  PixelRegion area,
) {
  final List<int> packed = <int>[];
  for (int row = area.top; row < area.top + area.height; row++) {
    for (int column = area.left; column < area.left + area.width; column++) {
      final int index = (row * syntheticFrameWidth + column) * 4;
      if (pixelFormat == 'gray') {
        packed.add(
          (77 * rgba[index] + 150 * rgba[index + 1] + 29 * rgba[index + 2]) >>
              8,
        );
      } else {
        packed.addAll(<int>[rgba[index], rgba[index + 1], rgba[index + 2]]);
      }
    }
  }
  return Uint8List.fromList(packed);
}

/// 가짜 네이티브: 요청 시각 > 프레임 번호 > 합성 화면 포장 (영역이 화면 밖이면 전체), 호출 기록
/// shouldFail 이면 매번, failingCallCount 이면 처음 N번 read_failed (failureMessage)
List<Map<Object?, Object?>> installFakeSequentialNative({
  bool shouldFail = false,
  int failingCallCount = 0,
  String failureMessage = 'codec',
}) {
  final List<Map<Object?, Object?>> calls = <Map<Object?, Object?>>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (MethodCall call) async {
        if (call.method != 'readFrames') return null;
        final Map<Object?, Object?> arguments =
            call.arguments as Map<Object?, Object?>;
        calls.add(arguments);
        if (shouldFail || calls.length <= failingCallCount) {
          throw PlatformException(code: 'read_failed', message: failureMessage);
        }
        final Map<Object?, Object?>? crop =
            arguments['cropRegion'] as Map<Object?, Object?>?;
        final PixelRegion full = const PixelRegion(
          left: 0,
          top: 0,
          width: syntheticFrameWidth,
          height: syntheticFrameHeight,
        );
        final PixelRegion? region = crop == null
            ? null
            : PixelRegion(
                left: crop['left']! as int,
                top: crop['top']! as int,
                width: crop['width']! as int,
                height: crop['height']! as int,
              );
        final bool isCropped =
            region != null &&
            region.left + region.width <= syntheticFrameWidth &&
            region.top + region.height <= syntheticFrameHeight;
        return <String, Object?>{
          'width': syntheticFrameWidth,
          'height': syntheticFrameHeight,
          'isCropped': isCropped,
          'frames': <Uint8List>[
            for (final Object? time
                in arguments['timestampsMicroseconds']! as List<Object?>)
              _packLikeNative(
                syntheticRgbaOf((time! as int) * 30 ~/ 1000000),
                arguments['pixelFormat']! as String,
                isCropped ? region : full,
              ),
          ],
        };
      });
  return calls;
}

/// 원본 크기 응답 대역: 영역 크기 화소를 프레임 번호 값으로 채움, 호출마다 (영역 left, 프레임 번호들, 응답 화소 바이트) 기록
List<({int left, List<int> frames, int replyBytes})> installSizedNative() {
  final List<({int left, List<int> frames, int replyBytes})> calls =
      <({int left, List<int> frames, int replyBytes})>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (MethodCall call) async {
        final Map<Object?, Object?> arguments =
            call.arguments as Map<Object?, Object?>;
        final Map<Object?, Object?> crop =
            arguments['cropRegion']! as Map<Object?, Object?>;
        final int frameBytes =
            (crop['width']! as int) * (crop['height']! as int) * 3;
        final List<int> frames = <int>[
          for (final Object? time
              in arguments['timestampsMicroseconds']! as List<Object?>)
            (time! as int) * 30 ~/ 1000000,
        ];
        calls.add((
          left: crop['left']! as int,
          frames: frames,
          replyBytes: frameBytes * frames.length,
        ));
        return <String, Object?>{
          'width': arguments['outputWidth'],
          'height': arguments['outputHeight'],
          'isCropped': true,
          'frames': <Uint8List>[
            for (final int frame in frames)
              Uint8List(frameBytes)..fillRange(0, frameBytes, frame),
          ],
        };
      });
  return calls;
}

/// 썸네일 경로 대역: 읽은 횟수만 세고 빈 프레임
class CountingThumbnailSource implements SwingVideoFileSource {
  int grayReadCount = 0;

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    grayReadCount++;
    return <GrayFrame>[
      for (final int frameIndex in frameIndices)
        GrayFrame(
          width: 1,
          height: 1,
          pixels: Uint8List(1),
          timeSeconds: frameIndex / videoInfo.framesPerSecond,
        ),
    ];
  }

  @override
  Future<SourceSize> readSourceSize() async =>
      (width: syntheticFrameWidth, height: syntheticFrameHeight);

  @override
  Future<SwingVideoInfo> readVideoInfo() async => syntheticVideoInfo;

  @override
  Future<AudioSamples?> readAudioSamples() async => null;

  @override
  void planGrayFrames(List<int> frameIndices, SwingVideoInfo videoInfo) {}

  @override
  void planSourceFrames(List<int> frameIndices) {}

  @override
  Future<List<RegionFrame>> readRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) => throw UnimplementedError();

  @override
  Future<List<RgbPlane>> readColorRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) => throw UnimplementedError();

  @override
  Future<List<GrayFrame>> readSceneFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) => throw UnimplementedError();
}

/// 계측 받는 쪽: 횟수·작업 시간을 지표에 모음
class MetricsTraceListener implements AnalysisTraceListener {
  final AnalysisWorkMetrics metrics = AnalysisWorkMetrics();

  @override
  void onCounted(String counterName, int amount) =>
      metrics.addCount(counterName, amount);

  @override
  void onWorkTimed(String workName, int elapsedMicroseconds, int itemCount) =>
      metrics.addWork(
        workName: workName,
        stageName: 'model',
        elapsedMicroseconds: elapsedMicroseconds,
        itemCount: itemCount,
        sessionElapsedMilliseconds: 0,
      );

  @override
  void onAnalysisFinished(AnalysisTraceOutcome outcome) {}

  @override
  void onNoted(String line) {}

  @override
  void onProgress(AnalysisTraceProgress progress) {}

  @override
  void onStageFinished(String stageName, int elapsedMilliseconds) {}

  @override
  void onStageStarted(String stageName) {}
}

SequentialDecoderSwingSource createSequentialSource(
  CountingThumbnailSource thumbnailSource, {
  bool Function()? isAppInForeground,
  MemoryBudgetTierSettings? memoryBudgetSettings,
}) => SequentialDecoderSwingSource(
  thumbnailSource: thumbnailSource,
  frameReader: const NativeSequentialFrameReader('/videos/swing.mp4'),
  isAppInForeground: isAppInForeground ?? () => true,
  readMemoryBudgetSettings: () =>
      memoryBudgetSettings ?? MemoryBudgetTierTable.unmanagedSettings,
);
