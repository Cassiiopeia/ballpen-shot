import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/data/region_plane_converter.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_color_region_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_scene_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/foot_roi_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';

/// 개발 컴퓨터의 ffmpeg로 영상 파일을 읽는 시험용 소스
/// 처음 읽을 때 전 프레임을 분석 해상도 회색으로 한 번 디코드해 두고 번호로 꺼냄 (원본 해상도 영역은 구간만 디코드)
/// 폰 재현 옵션: JPEG 왕복(isJpegRoundTrip), 프레임 번호 밀림(frameOffset)
/// 오디오 조건 실험(audioCondition): original 원본, none 트랙 없음, silent 무음 트랙, weak 약화(-30dB, 100Hz 고역 통과)
class FfmpegSwingSource
    implements
        SwingFrameSource,
        SwingAudioSource,
        SwingColorRegionSource,
        SwingSceneSource {
  FfmpegSwingSource(
    this.videoPath, {
    required this.framesPerSecond,
    this.analysisLongSidePixels = SwingFrameSource.analysisLongSidePixels,
    this.isJpegRoundTrip = false,
    this.frameOffset = 0,
    this.audioCondition = 'original',
  });

  static const String ffmpegPath = '/opt/homebrew/bin/ffmpeg';
  static const String ffprobePath = '/opt/homebrew/bin/ffprobe';
  static const int audioSampleRate = 22050;
  // JPEG 품질 90 상당 ffmpeg mjpeg -q:v 값
  static const String jpegQualityScale = '3';

  final String videoPath;
  final double framesPerSecond;
  final int analysisLongSidePixels;
  // 폰(pro_video_editor)처럼 프레임을 JPEG로 한 번 거침
  final bool isJpegRoundTrip;
  // 읽는 프레임 번호에 더하는 값 (프레임 시각 어긋남 재현용)
  final int frameOffset;
  final String audioCondition;
  int readFrameCount = 0;
  int decodeMilliseconds = 0;
  // 분석 크기(너비)별 전 프레임 회색
  final Map<int, Uint8List> _decodedFramesByWidth = <int, Uint8List>{};

  /// 파일의 평균 fps를 읽어 소스 생성 (실제 영상용)
  static Future<FfmpegSwingSource> open(
    String videoPath, {
    bool isJpegRoundTrip = false,
    int frameOffset = 0,
    String audioCondition = 'original',
  }) async {
    final _ProbeResult probe = await _probe(videoPath);
    return FfmpegSwingSource(
      videoPath,
      framesPerSecond: probe.framesPerSecond,
      isJpegRoundTrip: isJpegRoundTrip,
      frameOffset: frameOffset,
      audioCondition: audioCondition,
    );
  }

  /// ffprobe JSON > 크기(회전 반영), fps, 프레임 수, 영상 시작 시각
  static Future<_ProbeResult> _probe(String videoPath) async {
    final ProcessResult probe = await Process.run(ffprobePath, <String>[
      '-v',
      'error',
      '-select_streams',
      'v:0',
      '-show_entries',
      'stream=width,height,nb_frames,avg_frame_rate,start_time:stream_side_data=rotation',
      '-of',
      'json',
      videoPath,
    ]);
    final Map<String, dynamic> stream =
        (jsonDecode(probe.stdout as String)['streams'] as List<dynamic>).first
            as Map<String, dynamic>;
    final List<String> rate = (stream['avg_frame_rate'] as String).split('/');
    final num rotation =
        ((stream['side_data_list'] as List<dynamic>?) ?? <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map((Map<String, dynamic> data) => data['rotation'] as num?)
            .whereType<num>()
            .firstOrNull ??
        0;
    // 90/270도 회전 메타 영상은 ffmpeg가 자동 회전하므로 가로세로를 맞바꿈
    final bool isQuarterTurn = rotation.abs().round() % 180 == 90;
    final int width = stream['width'] as int;
    final int height = stream['height'] as int;
    return _ProbeResult(
      framesPerSecond: double.parse(rate[0]) / double.parse(rate[1]),
      width: isQuarterTurn ? height : width,
      height: isQuarterTurn ? width : height,
      frameCount: int.parse(stream['nb_frames'] as String),
      startSeconds: double.tryParse('${stream['start_time']}') ?? 0,
    );
  }

  @override
  Future<SwingVideoInfo> readVideoInfo() async {
    final _ProbeResult probe = await _probe(videoPath);
    final double scale =
        analysisLongSidePixels /
        (probe.width > probe.height ? probe.width : probe.height);
    return SwingVideoInfo(
      framesPerSecond: framesPerSecond,
      durationSeconds: probe.frameCount / framesPerSecond,
      videoStartSeconds: probe.startSeconds,
      analysisWidth: (probe.width * scale / 2).round() * 2,
      analysisHeight: (probe.height * scale / 2).round() * 2,
    );
  }

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    final Uint8List bytes = _decodedFramesByWidth[videoInfo.analysisWidth] ??=
        await _decodeAllFrames(videoInfo);
    final int frameBytes = videoInfo.analysisWidth * videoInfo.analysisHeight;
    final int decodedFrameCount = bytes.length ~/ frameBytes;
    int clampIndex(int frameIndex) =>
        (frameIndex + frameOffset).clamp(0, decodedFrameCount - 1);
    readFrameCount += frameIndices.length;
    return <GrayFrame>[
      for (final int frameIndex in frameIndices)
        GrayFrame(
          width: videoInfo.analysisWidth,
          height: videoInfo.analysisHeight,
          pixels: Uint8List.sublistView(
            bytes,
            clampIndex(frameIndex) * frameBytes,
            (clampIndex(frameIndex) + 1) * frameBytes,
          ),
          timeSeconds: frameIndex / videoInfo.framesPerSecond,
        ),
    ];
  }

  Future<Uint8List> _decodeAllFrames(SwingVideoInfo videoInfo) async {
    final Stopwatch watch = Stopwatch()..start();
    final String scaleFilter =
        'scale=${videoInfo.analysisWidth}:${videoInfo.analysisHeight}:flags=area';
    String inputPath = videoPath;
    File? jpegFile;
    if (isJpegRoundTrip) {
      // 분석 해상도 컬러 프레임 > JPEG 압축 파일 (폰은 JPEG로 받아 다시 풀어 회색으로 바꿈)
      jpegFile = File(
        '${Directory.systemTemp.path}/ffmpeg_swing_${videoPath.hashCode}.mkv',
      );
      await Process.run(ffmpegPath, <String>[
        '-y',
        '-loglevel',
        'error',
        '-i',
        videoPath,
        '-vf',
        scaleFilter,
        '-fps_mode',
        'passthrough',
        '-c:v',
        'mjpeg',
        '-q:v',
        jpegQualityScale,
        jpegFile.path,
      ]);
      inputPath = jpegFile.path;
    }
    final ProcessResult decoded = await Process.run(ffmpegPath, <String>[
      '-loglevel',
      'error',
      '-i',
      inputPath,
      '-vf',
      isJpegRoundTrip ? 'format=gray' : '$scaleFilter,format=gray',
      '-fps_mode',
      'passthrough',
      '-f',
      'rawvideo',
      '-',
    ], stdoutEncoding: null);
    jpegFile?.deleteSync();
    decodeMilliseconds = watch.elapsedMilliseconds;
    return Uint8List.fromList(decoded.stdout as List<int>);
  }

  @override
  Future<SourceSize> readSourceSize() async {
    final _ProbeResult probe = await _probe(videoPath);
    final int longSide = probe.width > probe.height
        ? probe.width
        : probe.height;
    final double scale = longSide > FootRoiSettings.maximumSourceLongSidePixels
        ? FootRoiSettings.maximumSourceLongSidePixels / longSide
        : 1;
    return (
      width: (probe.width * scale / 2).round() * 2,
      height: (probe.height * scale / 2).round() * 2,
    );
  }

  /// 구간 시작 시각으로 건너뛴 뒤 영역만 잘라 디코드 (번호는 일정 간격이어야 함)
  @override
  Future<List<RegionFrame>> readRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) async {
    final Uint8List bytes = await _decodeRegionRgb(
      frameIndices,
      videoInfo,
      region,
    );
    final int frameBytes = region.width * region.height * 3;
    return <RegionFrame>[
      for (int position = 0; position < bytes.length ~/ frameBytes; position++)
        RegionPlaneConverter.cut(
          pixels: Uint8List.sublistView(
            bytes,
            position * frameBytes,
            (position + 1) * frameBytes,
          ),
          imageWidth: region.width,
          bytesPerPixel: 3,
          region: PixelRegion(
            left: 0,
            top: 0,
            width: region.width,
            height: region.height,
          ),
          timeSeconds: frameIndices[position] / videoInfo.framesPerSecond,
        ),
    ];
  }

  /// 카메라 움직임 단계용 원본 해상도 회색 (없으면 선이 앱과 다름, #668)
  @override
  Future<List<GrayFrame>> readSceneFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    final SourceSize size = await readSourceSize();
    final List<RgbPlane> planes = await readColorRegionFrames(
      frameIndices,
      videoInfo,
      PixelRegion(left: 0, top: 0, width: size.width, height: size.height),
    );
    return <GrayFrame>[
      for (final (int position, RgbPlane plane) in planes.indexed)
        GrayFrame(
          width: size.width,
          height: size.height,
          pixels: Uint8List.fromList(<int>[
            for (int i = 0; i < size.width * size.height; i++)
              (plane.rgb[i * 3] * 299 +
                      plane.rgb[i * 3 + 1] * 587 +
                      plane.rgb[i * 3 + 2] * 114) ~/
                  1000,
          ]),
          timeSeconds: frameIndices[position] / videoInfo.framesPerSecond,
        ),
    ];
  }

  /// 학습 모델 입력: 영역 RGB (왼쪽 위 = 영역 위치)
  @override
  Future<List<RgbPlane>> readColorRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) async {
    final Uint8List bytes = await _decodeRegionRgb(
      frameIndices,
      videoInfo,
      region,
    );
    final int frameBytes = region.width * region.height * 3;
    return <RgbPlane>[
      for (int position = 0; position < bytes.length ~/ frameBytes; position++)
        RgbPlane(
          width: region.width,
          height: region.height,
          rgb: Uint8List.sublistView(
            bytes,
            position * frameBytes,
            (position + 1) * frameBytes,
          ),
          left: region.left,
          top: region.top,
        ),
    ];
  }

  /// 프레임 번호(일정 간격) > 원본 크기로 맞춘 화면에서 영역만 RGB24
  Future<Uint8List> _decodeRegionRgb(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) async {
    final _ProbeResult probe = await _probe(videoPath);
    final SourceSize size = await readSourceSize();
    double toSeconds(num frame) =>
        probe.startSeconds + frame / videoInfo.framesPerSecond;
    final double first = toSeconds(frameIndices.first + frameOffset - 0.5);
    final double last = toSeconds(frameIndices.last + frameOffset + 0.5);
    final int stride = frameIndices.length > 1
        ? frameIndices[1] - frameIndices[0]
        : 1;
    final ProcessResult decoded = await Process.run(ffmpegPath, <String>[
      '-loglevel',
      'error',
      '-ss',
      '${first > 1 ? first - 1 : 0}',
      '-copyts',
      '-i',
      videoPath,
      '-an',
      '-vf',
      "select='between(t,$first,$last)*not(mod(round((t-$first)*"
          "${videoInfo.framesPerSecond}-0.5),$stride))',"
          'scale=${size.width}:${size.height},'
          'format=rgb24,crop=${region.width}:${region.height}:'
          '${region.left}:${region.top}:exact=1',
      '-fps_mode',
      'passthrough',
      '-frames:v',
      '${frameIndices.length}',
      '-f',
      'rawvideo',
      '-',
    ], stdoutEncoding: null);
    return Uint8List.fromList(decoded.stdout as List<int>);
  }

  @override
  Future<AudioSamples?> readAudioSamples() async {
    // 트랙 없음 조건: 앱의 오디오 트랙 없음 경로와 같음
    if (audioCondition == 'none') return null;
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
      ..._conditionArguments(audioCondition),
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

/// 오디오 조건 > ffmpeg 필터 인자 (silent 무음 트랙, weak -30dB 약화)
List<String> _conditionArguments(String audioCondition) =>
    switch (audioCondition) {
      'silent' => <String>['-af', 'volume=0'],
      'weak' => <String>['-af', 'volume=-30dB,highpass=f=100'],
      _ => <String>[],
    };

class _ProbeResult {
  const _ProbeResult({
    required this.framesPerSecond,
    required this.width,
    required this.height,
    required this.frameCount,
    required this.startSeconds,
  });

  final double framesPerSecond;
  final int width;
  final int height;
  final int frameCount;
  // 첫 영상 프레임의 시각 (초)
  final double startSeconds;
}
