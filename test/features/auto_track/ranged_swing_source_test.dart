import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/auto_track/data/ranged_swing_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_video_file_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';

// 10fps 100초 영상, 소리는 영상보다 0.5초 앞에서 시작, 표본 값 = 표본 번호
class _FakeSource implements SwingVideoFileSource {
  final List<int> readFrames = <int>[];
  (int, int)? requestedSize;

  @override
  Future<SwingVideoInfo> readVideoInfo() async => const SwingVideoInfo(
    framesPerSecond: 10,
    durationSeconds: 100,
    analysisWidth: 4,
    analysisHeight: 4,
    videoStartSeconds: 0.5,
  );

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    readFrames.addAll(frameIndices);
    requestedSize = (videoInfo.analysisWidth, videoInfo.analysisHeight);
    return <GrayFrame>[
      for (final int frameIndex in frameIndices)
        GrayFrame(
          width: 1,
          height: 1,
          pixels: Uint8List(1),
          timeSeconds: frameIndex / 10,
        ),
    ];
  }

  @override
  Future<AudioSamples?> readAudioSamples() async => AudioSamples(
    samples: Float32List.fromList(<double>[
      for (int index = 0; index < 1005; index++) index.toDouble(),
    ]),
    sampleRate: 10,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'reads only the range and rebases frame numbers, times, sound',
    () async {
      final _FakeSource inner = _FakeSource();
      final RangedSwingSource source = RangedSwingSource(
        inner: inner,
        start: const Duration(seconds: 40),
        end: const Duration(seconds: 62),
      );

      final SwingVideoInfo videoInfo = await source.readVideoInfo();
      expect(videoInfo.totalFrameCount, 220);
      expect(videoInfo.videoStartSeconds, 0.5);
      expect(source.startOffset, const Duration(seconds: 40));

      final List<GrayFrame> frames = await source.readGrayFrames(<int>[
        0,
        219,
      ], videoInfo);
      expect(inner.readFrames, <int>[400, 619]);
      expect(frames.first.timeSeconds, 0);
      expect(frames.last.timeSeconds, closeTo(21.9, 1e-9));

      // 단계가 요청한 분석 크기는 그대로 전달
      await source.readGrayFrames(
        <int>[0],
        const SwingVideoInfo(
          framesPerSecond: 10,
          durationSeconds: 22,
          analysisWidth: 8,
          analysisHeight: 6,
        ),
      );
      expect(inner.requestedSize, (8, 6));

      final AudioSamples audio = (await source.readAudioSamples())!;
      // 원본 40.5초 > 62.5초
      expect(audio.samples.first, 400);
      expect(audio.samples.length, 225);
    },
  );
}
