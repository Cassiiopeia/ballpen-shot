import 'package:in_app_review/in_app_review.dart';

/// 스토어 공식 별점 창 (Android Play In-App Review, iOS SKStoreReviewController)
/// 실제 표시 여부는 스토어가 정하고 앱은 알 수 없음
class StoreReviewService {
  const StoreReviewService();

  /// 요청했으면 true, 이 기기·설치에서 지원하지 않으면 false
  Future<bool> request() async {
    final InAppReview review = InAppReview.instance;
    if (!await review.isAvailable()) return false;
    await review.requestReview();
    return true;
  }
}
