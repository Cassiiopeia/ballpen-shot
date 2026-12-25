/// 저장·공유 영상의 파일 이름: BallPinShot_yyyyMMdd_HHmmss.mp4 (기기 현지 시각), 같은 초면 _2, _3
/// 사용자 정보(샷·장소 이름)는 넣지 않음 (#879)
class ExportFileNamer {
  ExportFileNamer({this.readNow = DateTime.now});

  static const String _prefix = 'BallPinShot';
  static const String _extension = '.mp4';

  final DateTime Function() readNow;
  // 같은 초에 만든 수를 세는 기준
  String? _lastTimestamp;
  int _countInSameSecond = 0;

  String next() {
    final DateTime now = readNow().toLocal();
    final String timestamp =
        '${now.year}${_pad(now.month)}${_pad(now.day)}'
        '_${_pad(now.hour)}${_pad(now.minute)}${_pad(now.second)}';
    _countInSameSecond = timestamp == _lastTimestamp
        ? _countInSameSecond + 1
        : 1;
    _lastTimestamp = timestamp;
    final String suffix = _countInSameSecond > 1 ? '_$_countInSameSecond' : '';
    return '${_prefix}_$timestamp$suffix$_extension';
  }

  static String _pad(int value) => value.toString().padLeft(2, '0');
}
