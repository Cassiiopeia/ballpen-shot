import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

final betaOpenNoticeServiceProvider = Provider<BetaOpenNoticeService>(
  (Ref ref) => BetaOpenNoticeService(
    preferenceStore: ref.watch(appPreferenceStoreProvider),
  ),
);

/// 베타 오픈 공지: 본 기록이 없으면 앱을 켤 때 한 번 (새로 설치·업데이트 공통)
/// 확인·표시 중에는 다른 처음 안내가 waitUntilClosed 로 기다림 (겹침 방지)
class BetaOpenNoticeService {
  BetaOpenNoticeService({required AppPreferenceStore preferenceStore})
    : _preferenceStore = preferenceStore;

  // preferences.json: 베타 오픈 공지를 봤는지 (true 봄)
  static const String hasSeenPreferenceKey = 'hasSeenBetaOpenNotice';
  static const String _logTag = 'beta open notice';

  final AppPreferenceStore _preferenceStore;

  // 본 기록 확인·공지 표시 중일 때만 있음 (닫히면 완료)
  Completer<void>? _pendingNoticeCompleter;

  /// 띄울 차례면 true: 본 기록 확인 > 없으면 바로 기록 (닫는 방법과 무관하게 한 번), 띄운 쪽이 닫힌 뒤 markClosed
  Future<bool> tryStartShowing() async {
    if (_pendingNoticeCompleter != null) return false;
    _pendingNoticeCompleter = Completer<void>();
    if (await _hasSeenNotice()) {
      markClosed();
      return false;
    }
    await _recordSeen();
    AppLogger.info(_logTag, 'shown');
    return true;
  }

  void markClosed() {
    _pendingNoticeCompleter?.complete();
    _pendingNoticeCompleter = null;
  }

  /// 공지가 닫힐 때까지 (확인·표시 중이 아니면 바로)
  Future<void> waitUntilClosed() =>
      _pendingNoticeCompleter?.future ?? Future<void>.value();

  /// 읽기 실패는 본 것으로 (실패가 이어질 때 매번 뜨지 않게)
  Future<bool> _hasSeenNotice() async {
    try {
      return await _preferenceStore.readBool(hasSeenPreferenceKey) ?? false;
    } catch (error) {
      _logFailure('load', error);
      return true;
    }
  }

  /// 저장 실패는 기록만 (이번 실행의 공지는 그대로 띄움)
  Future<void> _recordSeen() async {
    try {
      await _preferenceStore.writeBool(hasSeenPreferenceKey, isEnabled: true);
    } catch (error) {
      _logFailure('save', error);
    }
  }

  void _logFailure(String action, Object error) => AppLogger.warning(
    _logTag,
    '$action failed : reason=${FailureReasonClassifier.classify(error).name}',
    error: error,
  );
}
