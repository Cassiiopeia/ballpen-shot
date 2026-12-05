import 'package:flutter/foundation.dart';

/// 샷 영상 정보: 길이, 해상도, 프레임률, 파일 크기, 찍은 시각 (저장 때 한 번 읽어 색인에 보관)
@immutable
class ShotVideoInfo {
  const ShotVideoInfo({
    required this.duration,
    required this.widthPixels,
    required this.heightPixels,
    required this.framesPerSecond,
    required this.fileBytes,
    this.recordedAt,
  });

  // JSON 키
  static const String _durationMillisecondsKey = 'durationMs';
  static const String _widthPixelsKey = 'width';
  static const String _heightPixelsKey = 'height';
  static const String _framesPerSecondKey = 'fps';
  static const String _fileBytesKey = 'fileBytes';
  static const String _recordedAtKey = 'recordedAt';

  final Duration duration;

  /// 회전을 반영한 화면 표시 크기
  final int widthPixels;
  final int heightPixels;

  /// 프레임률 (모르면 0)
  final double framesPerSecond;
  final int fileBytes;

  /// 영상 메타데이터의 찍은 시각 (없으면 null)
  final DateTime? recordedAt;

  int get shortSidePixels =>
      widthPixels < heightPixels ? widthPixels : heightPixels;

  Map<String, Object?> toJson() => <String, Object?>{
    _durationMillisecondsKey: duration.inMilliseconds,
    _widthPixelsKey: widthPixels,
    _heightPixelsKey: heightPixels,
    _framesPerSecondKey: framesPerSecond,
    _fileBytesKey: fileBytes,
    _recordedAtKey: recordedAt?.toIso8601String(),
  };

  /// JSON > 영상 정보 (객체가 아니거나 길이를 읽을 수 없으면 null = 아직 안 읽음)
  static ShotVideoInfo? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? durationValue = json[_durationMillisecondsKey];
    if (durationValue is! int || durationValue < 0) return null;
    final Object? framesPerSecondValue = json[_framesPerSecondKey];
    final Object? recordedAtValue = json[_recordedAtKey];
    return ShotVideoInfo(
      duration: Duration(milliseconds: durationValue),
      widthPixels: _readCount(json[_widthPixelsKey]),
      heightPixels: _readCount(json[_heightPixelsKey]),
      framesPerSecond:
          framesPerSecondValue is num &&
              framesPerSecondValue.isFinite &&
              framesPerSecondValue > 0
          ? framesPerSecondValue.toDouble()
          : 0,
      fileBytes: _readCount(json[_fileBytesKey]),
      recordedAt: recordedAtValue is String
          ? DateTime.tryParse(recordedAtValue)
          : null,
    );
  }

  /// 0 이상 정수가 아니면 0
  static int _readCount(Object? countValue) =>
      countValue is int && countValue > 0 ? countValue : 0;
}
