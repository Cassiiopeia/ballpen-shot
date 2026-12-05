/// 파일 크기 > 짧은 문구 (1MB 이상 "12.3MB", 미만 "512KB")
abstract final class FileSizeLabelFormatter {
  static const int _bytesPerKilobyte = 1024;
  static const int _bytesPerMegabyte = _bytesPerKilobyte * 1024;

  static String format(int bytes) {
    return bytes >= _bytesPerMegabyte
        ? '${(bytes / _bytesPerMegabyte).toStringAsFixed(1)}MB'
        : '${(bytes / _bytesPerKilobyte).round()}KB';
  }
}
