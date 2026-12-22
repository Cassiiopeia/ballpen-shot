import 'package:ballpen_shot/features/ads/domain/ad_ledger.dart';

/// 저장 때 할 일: none 광고 없음, useCredit 적립분 1회 사용, offer 광고 권하기
enum SaveAdDecision { none, useCredit, offer }

/// 광고 노출 규칙 (순수 판정)
abstract final class AdPolicy {
  // 광고를 끝까지 보면 적립하는 광고 없는 저장 횟수
  static const int rewardedSaveCredits = 3;
  // 하루 복귀 전면 광고 상한
  static const int dailyReturnAdLimit = 3;
  // 전면 광고 사이 최소 간격
  static const Duration minimumReturnAdGap = Duration(minutes: 5);

  /// 첫 저장은 광고 없음 (첫 결과를 본 적 없는 사람에게 광고 금지)
  static SaveAdDecision decideSave(AdLedger ledger, {required bool isAdFree}) {
    if (isAdFree || ledger.completedSaveCount == 0) return SaveAdDecision.none;
    if (ledger.adFreeSaveCredits > 0) return SaveAdDecision.useCredit;
    return SaveAdDecision.offer;
  }

  /// 저장 2회 이상부터, 적립분이 없고, 하루 상한·간격을 지킬 때만
  static bool canShowReturnAd(
    AdLedger ledger,
    DateTime now, {
    required bool isAdFree,
  }) {
    if (isAdFree) return false;
    if (ledger.completedSaveCount < 2 || ledger.adFreeSaveCredits > 0) {
      return false;
    }
    if (ledger.returnAdDay == toDay(now) &&
        ledger.returnAdCountToday >= dailyReturnAdLimit) {
      return false;
    }
    final DateTime? last = ledger.lastFullScreenAdAt;
    return last == null || now.difference(last) >= minimumReturnAdGap;
  }

  static AdLedger noteReturnAdShown(AdLedger ledger, DateTime now) {
    final String day = toDay(now);
    return ledger.copyWith(
      returnAdDay: day,
      returnAdCountToday: ledger.returnAdDay == day
          ? ledger.returnAdCountToday + 1
          : 1,
      lastFullScreenAdAt: now,
    );
  }

  static String toDay(DateTime time) => time.toIso8601String().substring(0, 10);
}
