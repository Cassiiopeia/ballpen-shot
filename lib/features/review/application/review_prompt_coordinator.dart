import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/review/data/review_prompt_store.dart';
import 'package:ballpen_shot/features/review/data/store_review_service.dart';
import 'package:ballpen_shot/features/review/domain/review_prompt_policy.dart';

final storeReviewServiceProvider = Provider<StoreReviewService>(
  (Ref ref) => const StoreReviewService(),
);

// 시험에서 시계를 바꿔 넣음
final reviewPromptClockProvider = Provider<DateTime Function()>(
  (Ref ref) => DateTime.now,
);

// 앱 차원의 안내(새 버전 등)가 떠 있는지: 순환 의존을 피해 main 에서 연결
final reviewBlockerProvider = Provider<bool Function()>(
  (Ref ref) =>
      () => false,
);

final reviewPromptCoordinatorProvider = Provider<ReviewPromptCoordinator>(
  ReviewPromptCoordinator.new,
);

/// 별점 요청 흐름: 저장 성공 기록 > 판정 > 스토어 창 요청 > 요청 기록
/// 오류는 로그만 남기고 저장·공유 흐름에 알리지 않음
class ReviewPromptCoordinator {
  ReviewPromptCoordinator(this._ref);

  static const String _logTag = 'review';

  final Ref _ref;
  // 기록 읽기·쓰기가 겹치지 않게 차례로
  Future<void> _lastTask = Future<void>.value();

  ReviewPromptStore get _store =>
      ReviewPromptStore(_ref.read(appPreferenceStoreProvider));

  /// 갤러리 저장 성공 1번 (여러 샷 한 번에 저장도 1번)
  Future<void> recordSaveSucceeded() => _enqueue('record', () async {
    final ReviewPromptLedger next = (await _store.read()).withSave();
    await _store.write(next);
    AppLogger.info(_logTag, 'save recorded : count=${next.savedCount}');
  });

  /// 조건이 맞으면 창 요청 > '요청함'으로 기록 (보였는지는 알 수 없음)
  Future<void> requestIfDue() => _enqueue('request', () async {
    final ReviewPromptLedger ledger = await _store.read();
    final DateTime now = _ref.read(reviewPromptClockProvider)();
    final ReviewPromptDecision decision = ReviewPromptPolicy.decide(
      ledger,
      now,
    );
    AppLogger.info(_logTag, 'decision=${decision.name}');
    if (decision != ReviewPromptDecision.request) return;
    if (await _ref.read(storeReviewServiceProvider).request()) {
      await _store.write(ledger.withRequest(now));
      AppLogger.info(_logTag, 'requested');
    }
  });

  /// 개발자 도구: 기록 지우기
  Future<void> reset() =>
      _enqueue('reset', () => _store.write(const ReviewPromptLedger()));

  /// 개발자 도구: 조건과 무관하게 바로 요청 (기록하지 않음) > 요청했는지
  Future<bool> requestNow() async {
    try {
      return await _ref.read(storeReviewServiceProvider).request();
    } catch (error) {
      _logFailure('request now', error);
      return false;
    }
  }

  Future<void> _enqueue(String action, Future<void> Function() task) =>
      _lastTask = _lastTask.then((_) async {
        try {
          await task();
        } catch (error) {
          _logFailure(action, error);
        }
      });

  void _logFailure(String action, Object error) => AppLogger.warning(
    _logTag,
    '$action failed : reason=${FailureReasonClassifier.classify(error).name}',
    error: error,
  );
}
