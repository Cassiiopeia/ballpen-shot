import 'dart:io';
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';

/// 개발 컴퓨터의 ffmpeg로 영상 파일을 읽는 시험용 소스
/// 처음 읽을 때 전 프레임을 분석 해상도 회색으로 한 번 디코드해 두고 번호로 꺼냄
class FfmpegSwingSource implements SwingFrameSource, SwingAudioSource {
  FfmpegSwingSource(
    this.videoPath, {
    required this.framesPerSecond,
    this.analysisLongSidePixels = SwingFrameSource.analysisLongSidePixels,
  });

  static const String ffmpegPath = '/opt/homebrew/bin/ffmpeg';
  static const String ffprobePath = '/opt/homebrew/bin/ffprobe';
  static const int audioSampleRate = 22050;

  final String videoPath;
  final double framesPerSecond;
  final int analysisLongSidePixels;
  int readFrameCount = 0;
  int decodeMilliseconds = 0;
  Uint8List? _decodedFrames;

  /// 파일의 평균 fps를 읽어 소스 생성 (실제 영상용)
  static Future<FfmpegSwingSource> open(String videoPath) async {
    final ProcessResult probe = await Process.run(ffprobePath, <String>[
      '-v',
      'error',
      '-select_streams',
      'v:0',
      '-show_entries',
      'stream=avg_frame_rate',
      '-of',
      'csv=p=0',
      videoPath,
    ]);
    final List<String> rate = (probe.stdout as String).trim().split('/');
    return FfmpegSwingSource(
      videoPath,
      framesPerSecond: double.parse(rate[0]) / double.parse(rate[1]),
    );
  }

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
        analysisLongSidePixels / (width > height ? width : height);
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
    final Uint8List bytes = _decodedFrames ??= await _decodeAllFrames(
      videoInfo,
    );
    final int frameBytes = videoInfo.analysisWidth * videoInfo.analysisHeight;
    readFrameCount += frameIndices.length;
    return <GrayFrame>[
      for (final int frameIndex in frameIndices)
        GrayFrame(
          width: videoInfo.analysisWidth,
          height: videoInfo.analysisHeight,
          pixels: Uint8List.sublistView(
            bytes,
            frameIndex * frameBytes,
            (frameIndex + 1) * frameBytes,
          ),
          timeSeconds: frameIndex / videoInfo.framesPerSecond,
        ),
    ];
  }

  Future<Uint8List> _decodeAllFrames(SwingVideoInfo videoInfo) async {
    final Stopwatch watch = Stopwatch()..start();
    final ProcessResult decoded = await Process.run(ffmpegPath, <String>[
      '-loglevel',
      'error',
      '-i',
      videoPath,
      '-vf',
      'scale=${videoInfo.analysisWidth}:${videoInfo.analysisHeight}:flags=area,format=gray',
      '-fps_mode',
      'passthrough',
      '-f',
      'rawvideo',
      '-',
    ], stdoutEncoding: null);
    decodeMilliseconds = watch.elapsedMilliseconds;
    return Uint8List.fromList(decoded.stdout as List<int>);
  }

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
