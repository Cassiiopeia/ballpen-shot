import 'dart:io';
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';

/// 개발 컴퓨터의 ffmpeg로 영상 파일을 읽는 시험용 소스 (합성 영상 비교 전용)
class FfmpegSwingSource implements SwingFrameSource, SwingAudioSource {
  FfmpegSwingSource(this.videoPath, {required this.framesPerSecond});

  static const String ffmpegPath = '/opt/homebrew/bin/ffmpeg';
  static const String ffprobePath = '/opt/homebrew/bin/ffprobe';
  static const int audioSampleRate = 22050;

  final String videoPath;
  final double framesPerSecond;
  int readFrameCount = 0;

  @override
  Future<SwingVideoInfo> readVideoInfo() async {
    final ProcessResult probe = await Process.run(ffprobePath, <String>[
      '-v',
      'error',
      '-select_streams',
      'v:0',
      '-show_entries',
      'stream=width,height,nb_frames',
      '-of',
      'csv=p=0',
      videoPath,
    ]);
    final List<String> fields = (probe.stdout as String).trim().split(',');
    final int width = int.parse(fields[0]);
    final int height = int.parse(fields[1]);
    final double scale =
        SwingFrameSource.analysisLongSidePixels /
        (width > height ? width : height);
    return SwingVideoInfo(
      framesPerSecond: framesPerSecond,
      durationSeconds: int.parse(fields[2]) / framesPerSecond,
      analysisWidth: (width * scale).round(),
      analysisHeight: (height * scale).round(),
    );
  }

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    final String selection = frameIndices
        .map((int frameIndex) => 'eq(n\\,$frameIndex)')
        .join('+');
    final ProcessResult decoded = await Process.run(ffmpegPath, <String>[
      '-loglevel',
      'error',
      '-i',
      videoPath,
      '-vf',
      "select='$selection',scale=${videoInfo.analysisWidth}:${videoInfo.analysisHeight}:flags=area,format=gray",
      '-fps_mode',
      'passthrough',
      '-f',
      'rawvideo',
      '-',
    ], stdoutEncoding: null);
    final Uint8List bytes = Uint8List.fromList(decoded.stdout as List<int>);
    final int frameBytes = videoInfo.analysisWidth * videoInfo.analysisHeight;
    readFrameCount += frameIndices.length;
    return <GrayFrame>[
      for (final (int position, int frameIndex) in frameIndices.indexed)
        GrayFrame(
          width: videoInfo.analysisWidth,
          height: videoInfo.analysisHeight,
          pixels: Uint8List.sublistView(
            bytes,
            position * frameBytes,
            (position + 1) * frameBytes,
          ),
          timeSeconds: frameIndex / videoInfo.framesPerSecond,
        ),
    ];
  }

  @override
  Future<Uint8List?> readPreviewImage(double timeSeconds) async => null;

  @override
  Future<AudioSamples?> readAudioSamples() async {
    final ProcessResult decoded = await Process.run(ffmpegPath, <String>[
      '-loglevel',
      'error',
      '-i',
      videoPath,
      '-vn',
      '-ac',
      '1',
      '-ar',
      '$audioSampleRate',
      '-f',
      's16le',
      '-',
    ], stdoutEncoding: null);
    final Uint8List bytes = Uint8List.fromList(decoded.stdout as List<int>);
    if (bytes.length < audioSampleRate) return null;
    final Int16List raw = bytes.buffer.asInt16List(0, bytes.length ~/ 2);
    return AudioSamples(
      samples: Float32List.fromList(<double>[
        for (final int sample in raw) sample / 32768,
      ]),
      sampleRate: audioSampleRate,
    );
  }
}
