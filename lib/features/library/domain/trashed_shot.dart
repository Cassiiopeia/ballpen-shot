import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';

/// 최근 삭제한 샷 1건: 샷 전체, 지운 시각, 만료를 처음 본 시각, 지운 시각을 새로 시작했는지
/// 30일 지남 > 처음 본 실행은 표시만 > 다른 날 실행에서도 만료면 지움 (시계가 잠깐 앞선 경우 보호)
/// 지운 시각이 만든 시각보다 앞서면 시계가 틀린 것: 지금부터 다시 30일
/// 만든 시각이 아직 미래면 어느 쪽이 틀렸는지 몰라 한 번만 새로 시작 (시계가 만든 시각을 지나면 다시 30일)
@immutable
class TrashedShot {
  const TrashedShot({
    required this.shot,
    required this.deletedAt,
    this.expiredSeenAt,
    this.isRestartedBeforeCreated = false,
  });

  // 최근 삭제에 두는 기간
  static const Duration retention = Duration(days: 30);

  // JSON 키
  static const String _shotKey = 'shot';
  static const String _deletedAtKey = 'deletedAt';
  static const String _expiredSeenAtKey = 'expiredSeenAt';
  static const String _isRestartedBeforeCreatedKey = 'isRestartedBeforeCreated';

  final Shot shot;
  final DateTime deletedAt;
  // null: 아직 만료를 본 적 없음
  final DateTime? expiredSeenAt;
  // 만든 시각이 미래라 지운 시각을 이미 한 번 새로 시작함
  final bool isRestartedBeforeCreated;

  bool isExpired(DateTime now) => now.difference(deletedAt) >= retention;

  /// 지운 시각을 믿을 수 없음: 만든 시각보다 앞섬 (만든 시각이 미래인 동안은 새로 시작한 값을 믿음)
  bool isDeletedTimeWrong(DateTime now) =>
      deletedAt.isBefore(shot.createdAt) &&
      !(isRestartedBeforeCreated && shot.createdAt.isAfter(now));

  /// 남은 일수 (올림, 만료면 0)
  int countRemainingDays(DateTime now) {
    final Duration remaining = retention - now.difference(deletedAt);
    if (remaining <= Duration.zero) return 0;
    return (remaining.inSeconds / Duration.secondsPerDay).ceil();
  }

  /// 이번 실행에 완전히 지워도 되는지: 지운 시각이 정상 + 지금도 만료 + 앞선 날에 만료를 봤음
  bool canPurge(DateTime now) {
    final DateTime? seenAt = expiredSeenAt;
    return !isDeletedTimeWrong(now) &&
        seenAt != null &&
        isExpired(now) &&
        _toCalendarDay(now).isAfter(_toCalendarDay(seenAt));
  }

  /// 실행 때 맞추기: 틀린 지운 시각은 지금으로 > 만료를 처음 봤으면 적고, 만료가 아니게 됐으면 지움 (그 외는 자신)
  TrashedShot markExpiry(DateTime now) {
    if (isDeletedTimeWrong(now)) {
      return TrashedShot(
        shot: shot,
        deletedAt: now,
        isRestartedBeforeCreated: now.isBefore(shot.createdAt),
      );
    }
    final bool isExpiredNow = isExpired(now);
    if (isExpiredNow == (expiredSeenAt != null)) return this;
    return TrashedShot(
      shot: shot,
      deletedAt: deletedAt,
      expiredSeenAt: isExpiredNow ? now : null,
      isRestartedBeforeCreated: isRestartedBeforeCreated,
    );
  }

  static DateTime _toCalendarDay(DateTime time) {
    final DateTime local = time.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    _shotKey: shot.toJson(),
    _deletedAtKey: deletedAt.toIso8601String(),
    _expiredSeenAtKey: ?expiredSeenAt?.toIso8601String(),
    if (isRestartedBeforeCreated) _isRestartedBeforeCreatedKey: true,
  };

  /// JSON > 항목 (읽을 수 없으면 예외)
  factory TrashedShot.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('trashed shot is not an object');
    }
    final Object? seenAtValue = json[_expiredSeenAtKey];
    final Shot? shot = Shot.fromJson(json[_shotKey]);
    if (shot == null) {
      throw const FormatException('trashed shot is unreadable');
    }
    return TrashedShot(
      shot: shot,
      deletedAt: DateTime.parse(json[_deletedAtKey] as String),
      expiredSeenAt: seenAtValue is String
          ? DateTime.tryParse(seenAtValue)
          : null,
      isRestartedBeforeCreated: json[_isRestartedBeforeCreatedKey] == true,
    );
  }
}
