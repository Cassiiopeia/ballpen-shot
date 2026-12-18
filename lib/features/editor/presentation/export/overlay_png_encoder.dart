import 'dart:io';
import 'dart:typed_data';

/// 겹침 그림 PNG 인코딩: 16비트 그대로, 압축만 가볍게 (대부분 투명한 그림, #550)
/// 입력: 가로 x 세로 x 4채널 straight RGBA 실수값 (0~1, 범위 밖은 잘라냄)
Uint8List encodeOverlayPng(
  Float32List rgba,
  int widthPixels,
  int heightPixels,
) {
  final int channelsPerRow = widthPixels * 4;
  // 줄마다 앞에 필터 종류 1바이트 (0: 필터 없음), 채널마다 2바이트 (큰 자리 먼저)
  final Uint8List filtered = Uint8List((channelsPerRow * 2 + 1) * heightPixels);
  final Float32List scaled = Float32List(1);
  int write = 0;
  int read = 0;
  for (int row = 0; row < heightPixels; row++) {
    write++;
    for (int channel = 0; channel < channelsPerRow; channel++) {
      final int level = _toLevel(rgba[read++], scaled);
      filtered[write++] = level >> 8;
      filtered[write++] = level & 0xFF;
    }
  }
  // IHDR: 16비트, 색 종류 6 (RGBA)
  final ByteData header = ByteData(13)
    ..setUint32(0, widthPixels)
    ..setUint32(4, heightPixels)
    ..setUint8(8, 16)
    ..setUint8(9, 6);
  final BytesBuilder png = BytesBuilder(copy: false)..add(_signature);
  _addChunk(png, 'IHDR', header.buffer.asUint8List());
  _addChunk(
    png,
    'IDAT',
    ZLibEncoder(level: _compressionLevel).convert(filtered),
  );
  _addChunk(png, 'IEND', const <int>[]);
  return png.takeBytes();
}

// 실수 0~1 > 16비트: Flutter PNG 인코딩과 같은 값 (float32 곱 > 가장 가까운 정수, 절반은 짝수)
int _toLevel(double channelValue, Float32List scaled) {
  if (channelValue <= 0) return 0;
  if (channelValue >= 1) return 65535;
  scaled[0] = channelValue * 65535;
  final int lower = scaled[0].toInt();
  final double remainder = scaled[0] - lower;
  return remainder > 0.5 || (remainder == 0.5 && lower.isOdd)
      ? lower + 1
      : lower;
}

// zlib 가장 빠른 단계 (투명 영역이 대부분이라 크기 차이 작음)
const int _compressionLevel = 1;
const List<int> _signature = <int>[137, 80, 78, 71, 13, 10, 26, 10];

// PNG 청크: 길이 > 종류 > 내용 > CRC32(종류 + 내용)
void _addChunk(BytesBuilder png, String type, List<int> payload) {
  final Uint8List typed = Uint8List(4 + payload.length)
    ..setRange(0, 4, type.codeUnits)
    ..setRange(4, 4 + payload.length, payload);
  int crc = 0xFFFFFFFF;
  for (final int byte in typed) {
    crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >>> 8);
  }
  png
    ..add((ByteData(4)..setUint32(0, payload.length)).buffer.asUint8List())
    ..add(typed)
    ..add((ByteData(4)..setUint32(0, crc ^ 0xFFFFFFFF)).buffer.asUint8List());
}

final Uint32List _crcTable = Uint32List.fromList(<int>[
  for (int index = 0; index < 256; index++) _crcEntry(index),
]);

int _crcEntry(int index) {
  int remainder = index;
  for (int bit = 0; bit < 8; bit++) {
    remainder = remainder.isOdd
        ? 0xEDB88320 ^ (remainder >>> 1)
        : remainder >>> 1;
  }
  return remainder;
}
