import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot_content.dart';

/// 저장된 샷: 영상 사본 위치, 미리보기 위치, 편집 내용, 즐겨찾기, 만든·고친 시각
@immutable
class Shot {
  const Shot({
    required this.id,
    required this.videoRelativePath,
    this.thumbnailRelativePath,
    this.videoAspectRatio = defaultVideoAspectRatio,
    required this.content,
    this.isFavorite = false,
    required this.createdAt,
    required this.updatedAt,
  });

  // 비율을 모를 때 쓰는 세로 영상 비율 (가로 / 세로)
  static const double defaultVideoAspectRatio = 9 / 16;

  // JSON 키
  static const String _idKey = 'id';
  static const String _videoPathKey = 'videoPath';
  static const String _thumbnailPathKey = 'thumbnailPath';
  static const String _videoAspectRatioKey = 'videoAspectRatio';
  static const String _isFavoriteKey = 'isFavorite';
  static const String _createdAtKey = 'createdAt';
  static const String _updatedAtKey = 'updatedAt';

  final String id;

  /// 저장 폴더 기준 상대 경로: shots/{id}.{확장자}
  final String videoRelativePath;

  /// 저장 폴더 기준 상대 경로: shots/{id}.jpg (추출 실패 시 null)
  final String? thumbnailRelativePath;

  /// 영상 가로 / 세로
  final double videoAspectRatio;
  final ShotContent content;
  final bool isFavorite;
  final DateTime createdAt;
  final DateTime updatedAt;

  Shot copyWith({ShotContent? content, bool? isFavorite, DateTime? updatedAt}) {
    return Shot(
      id: id,
      videoRelativePath: videoRelativePath,
      thumbnailRelativePath: thumbnailRelativePath,
      videoAspectRatio: videoAspectRatio,
      content: content ?? this.content,
      isFavorite: isFavorite ?? this.isFavorite,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    _idKey: id,
    _videoPathKey: videoRelativePath,
    _thumbnailPathKey: thumbnailRelativePath,
    _videoAspectRatioKey: videoAspectRatio,
    ...content.toJson(),
    _isFavoriteKey: isFavorite,
    _createdAtKey: createdAt.toIso8601String(),
    _updatedAtKey: updatedAt.toIso8601String(),
  };

  /// JSON > 샷 (필수값 2개: id, videoPath 가 없으면 null, 그 외는 기본값)
  static Shot? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? idValue = json[_idKey];
    final Object? videoPathValue = json[_videoPathKey];
    if (idValue is! String || idValue.isEmpty) return null;
    if (videoPathValue is! String || videoPathValue.isEmpty) return null;
    final Object? thumbnailPathValue = json[_thumbnailPathKey];
    final Object? videoAspectRatioValue = json[_videoAspectRatioKey];
    final DateTime createdAt =
        _readDateTime(json[_createdAtKey]) ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return Shot(
      id: idValue,
      videoRelativePath: videoPathValue,
      thumbnailRelativePath:
          thumbnailPathValue is String && thumbnailPathValue.isNotEmpty
          ? thumbnailPathValue
          : null,
      videoAspectRatio:
          videoAspectRatioValue is num &&
              videoAspectRatioValue.isFinite &&
              videoAspectRatioValue > 0
          ? videoAspectRatioValue.toDouble()
          : defaultVideoAspectRatio,
      content: ShotContent.fromJson(json),
      isFavorite: json[_isFavoriteKey] == true,
      createdAt: createdAt,
      updatedAt: _readDateTime(json[_updatedAtKey]) ?? createdAt,
    );
  }

  static DateTime? _readDateTime(Object? dateTimeValue) =>
      dateTimeValue is String ? DateTime.tryParse(dateTimeValue) : null;
}
