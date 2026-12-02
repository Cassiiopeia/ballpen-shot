import 'dart:typed_data';

import '../domain/impact_sound_finder.dart';

/// WAV(PCM 16비트) 바이트 > 모노 표본. 형식이 다르거나 깨졌으면 null
abstract final class WavAudioParser {
  // RIFF 머리(12바이트) 뒤로 이어지는 조각의 머리 크기 (이름 4 + 길이 4)
  static const int riffHeaderBytes = 12;
  static const int chunkHeaderBytes = 8;
  // fmt 조각 안 위치: 형식 코드, 채널 수, 표본 속도, 표본당 비트 수
  static const int formatCodeOffset = 0;
  static const int channelCountOffset = 2;
  static const int sampleRateOffset = 4;
  static const int bitsPerSampleOffset = 14;
  // 형식 코드: 1 PCM, 0xFFFE 확장(PCM 포함)
  static const int pcmFormatCode = 1;
  static const int extensibleFormatCode = 0xFFFE;
  static const int supportedBitsPerSample = 16;
  // 16비트 표본 > -1..1 환산
  static const double sampleScale = 32768;

  static AudioSamples? parse(Uint8List wavBytes) {
    if (wavBytes.length < riffHeaderBytes + chunkHeaderBytes) return null;
    final ByteData wavByteData = ByteData.sublistView(wavBytes);
    int? channelCount;
    int? sampleRate;
    int chunkStart = riffHeaderBytes;
    while (chunkStart + chunkHeaderBytes <= wavBytes.length) {
      final String chunkName = String.fromCharCodes(
        wavBytes,
        chunkStart,
        chunkStart + 4,
      );
      final int chunkLength = wavByteData.getUint32(
        chunkStart + 4,
        Endian.little,
      );
      final int bodyStart = chunkStart + chunkHeaderBytes;
      if (chunkName == 'fmt ') {
        final int formatCode = wavByteData.getUint16(
          bodyStart + formatCodeOffset,
          Endian.little,
        );
        final int bitsPerSample = wavByteData.getUint16(
          bodyStart + bitsPerSampleOffset,
          Endian.little,
        );
        final bool isSupported =
            (formatCode == pcmFormatCode ||
                formatCode == extensibleFormatCode) &&
            bitsPerSample == supportedBitsPerSample;
        if (!isSupported) return null;
        channelCount = wavByteData.getUint16(
          bodyStart + channelCountOffset,
          Endian.little,
        );
        sampleRate = wavByteData.getUint32(
          bodyStart + sampleRateOffset,
          Endian.little,
        );
      } else if (chunkName == 'data') {
        if (channelCount == null || sampleRate == null || channelCount == 0) {
          return null;
        }
        // 스트리밍으로 쓴 파일은 길이가 실제보다 크게 적혀 있을 수 있음
        final int bodyEnd = bodyStart + chunkLength > wavBytes.length
            ? wavBytes.length
            : bodyStart + chunkLength;
        return _toMonoSamples(
          wavByteData,
          bodyStart,
          bodyEnd,
          channelCount,
          sampleRate,
        );
      }
      // 조각은 짝수 바이트 경계에 맞춤
      chunkStart = bodyStart + chunkLength + (chunkLength.isOdd ? 1 : 0);
    }
    return null;
  }

  /// 채널 평균 > 모노
  static AudioSamples _toMonoSamples(
    ByteData wavByteData,
    int bodyStart,
    int bodyEnd,
    int channelCount,
    int sampleRate,
  ) {
    const int bytesPerSample = supportedBitsPerSample ~/ 8;
    final int frameBytes = bytesPerSample * channelCount;
    final int frameCount = (bodyEnd - bodyStart) ~/ frameBytes;
    final Float32List samples = Float32List(frameCount);
    for (int frameIndex = 0; frameIndex < frameCount; frameIndex++) {
      int channelSum = 0;
      for (int channel = 0; channel < channelCount; channel++) {
        channelSum += wavByteData.getInt16(
          bodyStart + frameIndex * frameBytes + channel * bytesPerSample,
          Endian.little,
        );
      }
      samples[frameIndex] = channelSum / channelCount / sampleScale;
    }
    return AudioSamples(samples: samples, sampleRate: sampleRate);
  }
}
