/// 파일 크기 > 짧은 문구 (1GB 이상 "1.2GB", 1MB 이상 "12.3MB", 미만 "512KB")
abstract final class FileSizeLabelFormatter {
  static const int _bytesPerKilobyte = 1024;
  static const int _bytesPerMegabyte = _bytesPerKilobyte * 1024;

  static const int _bytesPerGigabyte = _bytesPerMegabyte * 1024;

  static String format(int bytes) {
    if (bytes >= _bytesPerGigabyte) {
      return '${(bytes / _bytesPerGigabyte).toStringAsFixed(1)}GB';
    }
    return bytes >= _bytesPerMegabyte
        ? '${(bytes / _bytesPerMegabyte).toStringAsFixed(1)}MB'
        : '${(bytes / _bytesPerKilobyte).round()}KB';
  }
}
