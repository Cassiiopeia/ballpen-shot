import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

final newShotMirrorProvider =
    NotifierProvider<NewShotMirrorNotifier, NewShotMirrorState>(
      NewShotMirrorNotifier.new,
    );

typedef NewShotMirrorState = ({bool isMirrored});

/// 새 영상을 좌우 반전해 시작할지 (설정 화면, 기본 끔). 저장된 샷의 반전 값은 바꾸지 않음
class NewShotMirrorNotifier extends Notifier<NewShotMirrorState> {
  // preferences.json: 새 영상 좌우 반전 (true 반전)
  static const String mirrorPreferenceKey = 'isNewShotMirrored';

  static const String _logTag = 'new shot mirror';

  // 불러오기 전에 사용자가 바꾼 값은 저장값으로 덮지 않음
  bool _hasUserChanged = false;
  late Future<void> _loading;

  @override
  NewShotMirrorState build() {
    _loading = _loadSavedPreference();
    return (isMirrored: false);
  }

  /// 저장값을 다 읽은 뒤의 값 (앱을 켜자마자 영상을 가져와도 설정대로)
  Future<bool> readIsMirrored() async {
    await _loading;
    return ref.mounted && state.isMirrored;
  }

  Future<void> _loadSavedPreference() async {
    try {
      final bool? isSavedMirrored = await ref
          .read(appPreferenceStoreProvider)
          .readBool(mirrorPreferenceKey);
      if (isSavedMirrored == null || _hasUserChanged || !ref.mounted) return;
      state = (isMirrored: isSavedMirrored);
    } catch (error) {
      _logFailure('load', FailureReasonClassifier.classify(error), error);
    }
  }

  /// 값 변경: 화면 먼저 반영 > 저장 (저장 실패는 기록만)
  Future<void> setIsMirrored({required bool isMirrored}) async {
    _hasUserChanged = true;
    state = (isMirrored: isMirrored);
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeBool(mirrorPreferenceKey, isEnabled: isMirrored);
    } catch (error) {
      _logFailure('save', FailureReasonClassifier.classify(error), error);
    }
  }

  void _logFailure(String action, FailureReason reason, Object error) =>
      AppLogger.warning(
        _logTag,
        '$action failed : reason=${reason.name}',
        error: error,
      );
}
