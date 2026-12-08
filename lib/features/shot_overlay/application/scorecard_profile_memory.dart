import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

final scorecardProfileMemoryProvider = Provider<ScorecardProfileMemory>(
  (Ref ref) => ScorecardProfileMemory(ref.watch(appPreferenceStoreProvider)),
);

/// 마지막 이름·골프장 (다음 샷 입력칸에 미리 채움): 기기 설정에만 저장, 로그·진단 자료에 값을 남기지 않음
class ScorecardProfileMemory {
  const ScorecardProfileMemory(this._store);

  // preferences.json: 마지막으로 입력한 이름·골프장
  static const String playerNamePreferenceKey = 'scorecardPlayerName';
  static const String courseNamePreferenceKey = 'scorecardCourseName';

  // 로그 접두사
  static const String _logTag = 'scorecard profile';

  final AppPreferenceStore _store;

  /// 저장값 (없거나 읽기 실패면 빈 글자)
  Future<({String playerName, String courseName})> read() async {
    try {
      return (
        playerName: await _store.readString(playerNamePreferenceKey) ?? '',
        courseName: await _store.readString(courseNamePreferenceKey) ?? '',
      );
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'load failed : reason=${FailureReasonClassifier.classify(error).name}',
      );
      return (playerName: '', courseName: '');
    }
  }

  /// 저장 (실패는 기록만)
  Future<void> write({
    required String playerName,
    required String courseName,
  }) async {
    try {
      await _store.writeString(playerNamePreferenceKey, playerName);
      await _store.writeString(courseNamePreferenceKey, courseName);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
      );
    }
  }
}
