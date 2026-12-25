import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

/// 지금 시각 (시험에서 다른 날짜를 넣음)
final currentTimeProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// 하루 분석 수 (분석을 시작한 새 영상): 센 날짜(기기 현지 0시 기준)와 그날의 수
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

  // 센 날짜가 이보다 더 앞서 있으면 잘못된 폰 날짜로 봄 (그 이하는 시간대 이동)
  static const int _maximumDaysAhead = 2;

  /// now 기준 값: 날짜가 지났으면 0, 시계를 조금 뒤로 돌렸으면 센 날짜와 수를 그대로 (늘지 않음)
  /// 센 날짜가 이틀 넘게 앞서 있으면 수는 두고 날짜만 오늘로 (그 날짜까지 잠기지 않게)
  DailyAnalysisCount rolledTo(DateTime now) {
    final DateTime today = toDay(now);
    if (today.isAfter(day)) return DailyAnalysisCount(day: today);
    return isTooFarAhead(now)
        ? DailyAnalysisCount(day: today, count: count)
        : this;
  }

  bool isTooFarAhead(DateTime now) =>
      day.isAfter(DateTime(now.year, now.month, now.day + _maximumDaysAhead));

  DailyAnalysisCount added() => DailyAnalysisCount(day: day, count: count + 1);

  /// countedDay 에 센 것 하나를 돌려줌: 날짜가 지났으면 그대로, 0 밑으로는 안 내려감
  DailyAnalysisCount refunded(DateTime countedDay) =>
      day == countedDay && count > 0
      ? DailyAnalysisCount(day: day, count: count - 1)
      : this;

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

/// 저장된 하루 분석 수 불러오기, 더하기, 돌려주기, 날짜가 바뀌면 0
class DailyAnalysisCountNotifier extends Notifier<DailyAnalysisCount> {
  // preferences.json: 하루 분석 수 {day, count}
  static const String preferenceKey = 'dailyAnalysisCount';
  static const String _logTag = 'daily analysis count';

  /// 저장값을 다 읽은 뒤 끝남: 남은 수를 판단하기 전에 기다림
  late final Future<void> restored = _load();

  // 다음 0시에 다시 계산
  Timer? _resetTimer;

  @override
  DailyAnalysisCount build() {
    ref.onDispose(() => _resetTimer?.cancel());
    restored;
    return DailyAnalysisCount(day: DailyAnalysisCount.toDay(_now()));
  }

  DateTime _now() => ref.read(currentTimeProvider)();

  /// 오늘 센 수
  int readTodayCount() => state.rolledTo(_now()).count;

  /// 날짜가 지났으면 0으로 바꿔 알림 + 다음 0시 예약 (자정, 앱 복귀, 남은 수 확인 전), 앞선 날짜를 되돌렸으면 저장
  void refresh() {
    final DateTime now = _now();
    final bool isCorrected = state.isTooFarAhead(now);
    state = state.rolledTo(now);
    // 되돌린 날짜를 바로 저장: 저장해 두지 않으면 켤 때마다 '오늘'이 밀림
    if (isCorrected) unawaited(_save());
    _resetTimer?.cancel();
    final Duration untilReset = state.resetAt.difference(now);
    if (untilReset > Duration.zero) _resetTimer = Timer(untilReset, refresh);
  }

  /// 분석 시작 1건 더하기
  Future<void> add() => _change('added', (DailyAnalysisCount today) {
    return today.added();
  });

  /// 실패·타구 0개로 끝난 1건 돌려주기
  Future<void> refund(DateTime countedDay) => _change(
    'refunded',
    (DailyAnalysisCount today) => today.refunded(countedDay),
  );

  /// 오늘 값 바꾸기 > 저장
  Future<void> _change(
    String changeName,
    DailyAnalysisCount Function(DailyAnalysisCount today) change,
  ) async {
    await restored;
    if (!ref.mounted) return;
    refresh();
    state = change(state);
    AppLogger.info(_logTag, '$changeName : count=${state.count}');
    await _save();
  }

  Future<void> _save() async {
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
      if (!ref.mounted) return;
      if (saved != null) state = saved;
      refresh();
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'load failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }
}
