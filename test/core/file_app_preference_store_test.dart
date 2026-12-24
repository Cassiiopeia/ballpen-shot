import 'dart:async';
import 'dart:io';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/preferences/file_app_preference_store.dart';

import '../support/table_test_runner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testRows(
    '설정 파일 저장소와 거기에 남는 이용 기록: 동시 쓰기, 하루 분석 수, 등급 판단',
    <String, FutureOr<void> Function()>{
      '거리 단위와 분석 방식을 같은 순간 저장해도 둘 다 읽힘 (한쪽이 덮이면 첫 실행 답이 사라짐)': () async {
        final Directory directory = await Directory.systemTemp.createTemp(
          'preference_store_test',
        );
        addTearDown(() => directory.delete(recursive: true));
        final FileAppPreferenceStore store = FileAppPreferenceStore(
          resolveDirectory: () async => directory,
        );
        await Future.wait(<Future<void>>[
          store.writeString('distanceUnit', 'yard'),
          store.writeString('analysisAccuracyMode', 'best'),
          store.writeBool('hasFinishedIntro', isEnabled: true),
        ]);
        expect(await store.readString('distanceUnit'), 'yard');
        expect(await store.readString('analysisAccuracyMode'), 'best');
        expect(await store.readBool('hasFinishedIntro'), isTrue);
      },
      '하루 분석 수: 날짜가 바뀌면 0, 시계를 뒤로 돌려도 늘지 않고, 저장 글 왕복': () {
        final DailyAnalysisCount counted = DailyAnalysisCount(
          day: DateTime(2026, 12, 24),
        ).added().added();
        expect(counted.rolledTo(DateTime(2026, 12, 24, 23, 59)).count, 2);
        expect(counted.rolledTo(DateTime(2026, 12, 25)).count, 0);
        expect(counted.rolledTo(DateTime(2026, 12, 23, 12)).count, 2);
        expect(counted.resetAt, DateTime(2026, 12, 25));
        expect(DailyAnalysisCount.fromJsonText(counted.toJsonText())!.count, 2);
        expect(DailyAnalysisCount.fromJsonText('broken'), isNull);
      },
      '등급 판단: 무료는 3개·다시 찾기 1회·투어, 구매자와 상품 없음은 제한 없음': () {
        const FeatureAccess free = FeatureAccess(AppTier.free);
        const FeatureAccess pro = FeatureAccess(AppTier.pro);
        const FeatureAccess unsellable = FeatureAccess(
          AppTier.free,
          isProOffered: false,
        );
        expect(free.toRemainingAnalyses(1), 2);
        expect(free.toRemainingAnalyses(5), 0);
        expect(free.canRefind(0), isTrue);
        expect(free.canRefind(1), isFalse);
        expect(free.hasAllLineStyles, isFalse);
        expect(free.canJoinShots, isFalse);
        for (final FeatureAccess unlimited in <FeatureAccess>[
          pro,
          unsellable,
        ]) {
          expect(unlimited.toRemainingAnalyses(99), isNull);
          expect(unlimited.canRefind(9), isTrue);
          expect(unlimited.hasAllLineStyles, isTrue);
        }
      },
    },
  );
}
