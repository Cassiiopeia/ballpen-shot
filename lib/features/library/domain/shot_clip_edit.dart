import 'package:flutter/foundation.dart';

/// 영상 자체에 거는 간단한 편집 (선·표식과 별개): 원본 소리 끄기
/// 기본값(none)이면 저장 키를 남기지 않아 저장 결과와 파일 내용이 편집 전과 같음
@immutable
class ShotClipEdit {
  const ShotClipEdit({this.isSoundMuted = false});

  static const ShotClipEdit none = ShotClipEdit();

  // JSON 키
  static const String _isSoundMutedKey = 'isSoundMuted';

  // true: 저장 영상에 소리 트랙 없음
  final bool isSoundMuted;

  bool get isNone => this == none;

  ShotClipEdit copyWith({bool? isSoundMuted}) =>
      ShotClipEdit(isSoundMuted: isSoundMuted ?? this.isSoundMuted);

  Map<String, Object?> toJson() => <String, Object?>{
    if (isSoundMuted) _isSoundMutedKey: true,
  };

  /// 없거나 읽을 수 없으면 none
  factory ShotClipEdit.fromJson(Object? json) => json is Map
      ? ShotClipEdit(isSoundMuted: json[_isSoundMutedKey] == true)
      : none;

  @override
  bool operator ==(Object other) =>
      other is ShotClipEdit && other.isSoundMuted == isSoundMuted;

  @override
  int get hashCode => isSoundMuted.hashCode;
}
