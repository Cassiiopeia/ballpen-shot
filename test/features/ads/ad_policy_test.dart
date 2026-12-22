import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/ads/domain/ad_ledger.dart';
import 'package:ballpen_shot/features/ads/domain/ad_policy.dart';

import '../../support/table_test_runner.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 22, 12);
  testRows('광고 노출 규칙', <String, void Function()>{
    '저장: 첫 저장·PRO는 없음, 적립분 먼저, 그 다음 권함': () {
      SaveAdDecision decide(AdLedger ledger, {bool isAdFree = false}) =>
          AdPolicy.decideSave(ledger, isAdFree: isAdFree);
      expect(decide(const AdLedger()), SaveAdDecision.none);
      expect(
        decide(const AdLedger(completedSaveCount: 1), isAdFree: true),
        SaveAdDecision.none,
      );
      expect(
        decide(const AdLedger(completedSaveCount: 1, adFreeSaveCredits: 1)),
        SaveAdDecision.useCredit,
      );
      expect(
        decide(const AdLedger(completedSaveCount: 1)),
        SaveAdDecision.offer,
      );
    },
    '복귀 전면: 저장 2회부터, 간격·하루 상한': () {
      bool can(AdLedger ledger) =>
          AdPolicy.canShowReturnAd(ledger, now, isAdFree: false);
      const AdLedger saved = AdLedger(completedSaveCount: 2);
      expect(can(const AdLedger(completedSaveCount: 1)), isFalse);
      expect(can(saved), isTrue);
      expect(
        can(
          saved.copyWith(
            lastFullScreenAdAt: now.subtract(const Duration(minutes: 4)),
          ),
        ),
        isFalse,
      );
      expect(
        can(
          saved.copyWith(
            returnAdDay: AdPolicy.toDay(now),
            returnAdCountToday: AdPolicy.dailyReturnAdLimit,
          ),
        ),
        isFalse,
      );
    },
  });
}
