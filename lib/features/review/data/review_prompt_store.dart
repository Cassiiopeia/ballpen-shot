import 'dart:convert';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/features/review/domain/review_prompt_policy.dart';

/// 별점 요청 기록 읽기·쓰기 (preferences.json 의 JSON 문자열)
class ReviewPromptStore {
  const ReviewPromptStore(this._preferences);

  static const String ledgerPreferenceKey = 'reviewPromptLedger';

  final AppPreferenceStore _preferences;

  Future<ReviewPromptLedger> read() async {
    final String? saved = await _preferences.readString(ledgerPreferenceKey);
    if (saved == null || saved.isEmpty) return const ReviewPromptLedger();
    return ReviewPromptLedger.fromJson(
      jsonDecode(saved) as Map<String, Object?>,
    );
  }

  Future<void> write(ReviewPromptLedger ledger) => _preferences.writeString(
    ledgerPreferenceKey,
    jsonEncode(ledger.toJson()),
  );
}
