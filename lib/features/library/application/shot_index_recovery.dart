import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/storage/utf8_file_reader.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/library/domain/trashed_shot.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';

/// 색인을 읽지 못할 때 목록 다시 만들기: 깨진 글의 온전한 샷 > 직전 정상본 > 샷 폴더의 영상
/// 영상(또는 보존한 HDR 원본)이 없는 샷은 넣지 않음 (이미 지운 샷이 되살아나지 않게)
abstract final class ShotIndexRecovery {
  // 색인에 적힌 샷 시작 모양 (toJson 은 id 를 맨 앞에 씀)
  static const String _shotOpening = '{"id":"shot_';
  // 샷 영상 이름: shot_{마이크로초}_{16진수 4자리}.{확장자}
  static final RegExp _videoName = RegExp(
    r'^(shot_(\d+)_[0-9a-f]{4})\.([a-z0-9]{1,5})$',
  );
  // 영상이 아닌 샷 파일 확장자
  static const Set<String> _otherExtensions = <String>{'jpg', 'json', 'part'};

  /// damagedFile 이 먼저(더 새 것), backupFile 은 직전 정상본
  static Future<ShotLibraryIndex> recover({
    required File damagedFile,
    required File backupFile,
    required Directory shotsDirectory,
    required DateTime now,
  }) async {
    final Map<String, Shot> shotById = <String, Shot>{};
    final List<Object?> unreadableShotValues = <Object?>[];
    final ShotLibraryIndex? backup = await _readOrNull(backupFile);
    // 1) 깨진 글에서 온전한 샷 2) 직전 정상본에만 있는 샷
    for (final Shot shot in <Shot>[
      ...await _salvage(damagedFile),
      ...?backup?.shots,
    ]) {
      shotById.putIfAbsent(shot.id, () => shot);
    }
    unreadableShotValues.addAll(backup?.unreadableShotValues ?? <Object?>[]);
    final Map<String, String> videoNameById = await _listVideos(shotsDirectory);
    shotById.removeWhere((String id, _) => !videoNameById.containsKey(id));
    // 직전 정상본의 최근 삭제 (살린 샷·영상 없는 항목은 뺌): 영상만 남은 샷으로 되살리지 않게
    // 지운 시각은 지금부터 새로 셈: 그새 되살린 샷이 옛 만료 표시로 지워지지 않게
    final List<TrashedShot> trashedShots = <TrashedShot>[
      for (final TrashedShot trashed
          in backup?.trashedShots ?? const <TrashedShot>[])
        if (!shotById.containsKey(trashed.shot.id) &&
            videoNameById.containsKey(trashed.shot.id))
          TrashedShot(shot: trashed.shot, deletedAt: now),
    ];
    for (final TrashedShot trashed in trashedShots) {
      videoNameById.remove(trashed.shot.id);
    }
    // 3) 기록이 없는 영상은 선 없는 샷으로
    for (final MapEntry<String, String> video in videoNameById.entries) {
      shotById.putIfAbsent(video.key, () => _toBareShot(video.value, backup));
    }
    final List<Shot> shots = shotById.values.toList()
      ..sort(
        (Shot first, Shot second) =>
            first.createdAt.compareTo(second.createdAt),
      );
    if (shots.isNotEmpty) {
      AppLogger.info(
        'shot library index',
        'recovered : shots=${shots.length}'
            ' backup=${backup?.shots.length ?? -1}',
      );
    }
    return ShotLibraryIndex(
      shots: shots,
      unreadableShotValues: unreadableShotValues,
      trashedShots: trashedShots,
      unreadableTrashedValues:
          backup?.unreadableTrashedValues ?? const <Object?>[],
      defaultStyle: backup?.defaultStyle,
      isRecovered: shots.isNotEmpty,
    );
  }

  /// 정상본 > 색인, 없거나 깨졌으면 null
  static Future<ShotLibraryIndex?> _readOrNull(File file) async {
    if (!await file.exists()) return null;
    try {
      return ShotLibraryIndex.fromJson(jsonDecode(await readUtf8Text(file)));
    } on FormatException {
      return null;
    }
  }

  /// 깨진 글에서 괄호가 맞는 샷 객체만 골라 읽기 (깨진 바이트는 대체 문자)
  static Future<List<Shot>> _salvage(File file) async {
    if (!await file.exists()) return const <Shot>[];
    final String text = utf8.decode(
      await file.readAsBytes(),
      allowMalformed: true,
    );
    final List<Shot> shots = <Shot>[];
    for (
      int start = text.indexOf(_shotOpening);
      start >= 0;
      start = text.indexOf(_shotOpening, start + 1)
    ) {
      final Shot? shot = _parseObjectAt(text, start);
      if (shot != null) shots.add(shot);
    }
    return shots;
  }

  static Shot? _parseObjectAt(String text, int start) {
    int depth = 0;
    bool isInString = false;
    for (int position = start; position < text.length; position++) {
      final String character = text[position];
      if (isInString) {
        if (character == r'\') {
          position++;
        } else if (character == '"') {
          isInString = false;
        }
      } else if (character == '"') {
        isInString = true;
      } else if (character == '{') {
        depth++;
      } else if (character == '}' && --depth == 0) {
        try {
          return Shot.fromJson(jsonDecode(text.substring(start, position + 1)));
        } catch (_) {
          return null;
        }
      }
    }
    return null;
  }

  /// 샷 id > 영상 파일 이름 (HDR 교체 중 원본만 남은 것 포함)
  static Future<Map<String, String>> _listVideos(Directory directory) async {
    final Map<String, String> videoNameById = <String, String>{};
    if (!await directory.exists()) return videoNameById;
    await for (final FileSystemEntity entry in directory.list()) {
      if (entry is! File) continue;
      String name = entry.uri.pathSegments.last;
      if (name.endsWith(Shot.hdrOriginalSuffix)) {
        name = name.substring(0, name.length - Shot.hdrOriginalSuffix.length);
      }
      final RegExpMatch? match = _videoName.firstMatch(name);
      if (match == null || _otherExtensions.contains(match.group(3))) continue;
      videoNameById[match.group(1)!] = name;
    }
    return videoNameById;
  }

  static Shot _toBareShot(String videoName, ShotLibraryIndex? backup) {
    final RegExpMatch match = _videoName.firstMatch(videoName)!;
    final DateTime createdAt = DateTime.fromMicrosecondsSinceEpoch(
      int.tryParse(match.group(2)!) ?? 0,
    );
    return Shot(
      id: match.group(1)!,
      // 저장 폴더 이름은 색인의 상대 경로 규칙과 같음
      videoRelativePath: 'shots/$videoName',
      content: ShotContent(
        style: backup?.defaultStyle ?? trajectoryPresets.first.style,
      ),
      createdAt: createdAt,
      updatedAt: createdAt,
    );
  }
}
