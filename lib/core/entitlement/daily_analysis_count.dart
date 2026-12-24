import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

/// 지금 시각 (시험에서 다른 날짜를 넣음)
final currentTimeProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// 하루 분석 성공 수: 센 날짜(기기 현지 0시 기준)와 그날의 수
@immutable
class DailyAnalysisCount {
  const DailyAnalysisCount({required this.day, this.count = 0});

  // JSON 키
  static const String _dayKey = 'day';
  static const String _countKey = 'count';

  /// 센 날짜 (시각 0시, 기기 현지)
  final DateTime day;
  final int count;

  static DateTime toDay(DateTime time) =>
      DateTime(time.year, time.month, time.day);

  /// now 기준 값: 날짜가 지났으면 0, 시계를 뒤로 돌렸으면 센 날짜와 수를 그대로 (늘지 않음)
  DailyAnalysisCount rolledTo(DateTime now) =>
      toDay(now).isAfter(day) ? DailyAnalysisCount(day: toDay(now)) : this;

  DailyAnalysisCount added() => DailyAnalysisCount(day: day, count: count + 1);

  /// 다음에 다시 열리는 때 (센 날짜의 다음 0시)
  DateTime get resetAt => DateTime(day.year, day.month, day.day + 1);

  String toJsonText() => jsonEncode(<String, Object>{
    _dayKey: day.toIso8601String(),
    _countKey: count,
  });

  /// 저장 글 > 값 (없거나 깨졌으면 null)
  static DailyAnalysisCount? fromJsonText(String? text) {
    if (text == null) return null;
    try {
      final Object? json = jsonDecode(text);
      if (json is! Map) return null;
      final Object? dayValue = json[_dayKey];
      final Object? countValue = json[_countKey];
      final DateTime? day = dayValue is String
          ? DateTime.tryParse(dayValue)
          : null;
      if (day == null || countValue is! int || countValue < 0) return null;
      return DailyAnalysisCount(day: toDay(day), count: countValue);
    } on FormatException {
      return null;
    }
  }
}

final dailyAnalysisCountProvider =
    NotifierProvider<DailyAnalysisCountNotifier, DailyAnalysisCount>(
      DailyAnalysisCountNotifier.new,
    );

/// 저장된 하루 분석 수 불러오기와 더하기
class DailyAnalysisCountNotifier extends Notifier<DailyAnalysisCount> {
  // preferences.json: 하루 분석 성공 수 {day, count}
  static const String preferenceKey = 'dailyAnalysisCount';
  static const String _logTag = 'daily analysis count';

  /// 저장값을 다 읽은 뒤 끝남: 남은 수를 판단하기 전에 기다림
  late final Future<void> restored = _load();

  @override
  DailyAnalysisCount build() {
    restored;
    return DailyAnalysisCount(day: DailyAnalysisCount.toDay(_now()));
  }

  DateTime _now() => ref.read(currentTimeProvider)();

  /// 오늘 성공한 분석 수
  int readTodayCount() => state.rolledTo(_now()).count;

  /// 분석 성공 1건 더하기
  Future<void> add() async {
    await restored;
    if (!ref.mounted) return;
    state = state.rolledTo(_now()).added();
    AppLogger.info(_logTag, 'added : count=${state.count}');
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeString(preferenceKey, state.toJsonText());
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  Future<void> _load() async {
    try {
      final DailyAnalysisCount? saved = DailyAnalysisCount.fromJsonText(
        await ref.read(appPreferenceStoreProvider).readString(preferenceKey),
      );
      if (!ref.mounted || saved == null) return;
      state = saved.rolledTo(_now());
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'load failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }
}
