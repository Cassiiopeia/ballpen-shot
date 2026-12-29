import 'dart:async';
import 'dart:io';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/preferences/file_app_preference_store.dart';
import 'package:ballpen_shot/features/app_update/domain/app_update_snooze.dart';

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
      '폰 날짜가 미래였다 돌아오면 이틀 넘게 앞선 날짜만 오늘로, 수는 그대로 (#935)': () {
        final DailyAnalysisCount future = DailyAnalysisCount(
          day: DateTime(2026, 12, 28),
          count: 3,
        );
        final DailyAnalysisCount corrected = future.rolledTo(
          DateTime(2026, 12, 25, 9),
        );
        expect(corrected.day, DateTime(2026, 12, 25));
        expect(corrected.count, 3);
        expect(corrected.rolledTo(DateTime(2026, 12, 26)).count, 0);
        // 이틀까지는 시간대 이동으로 보고 그대로
        expect(future.rolledTo(DateTime(2026, 12, 26)), same(future));
      },
      'iOS 스토어 설명의 무료 하루 분석 수·다시 찾기 수가 등록부와 같음 (#788)': () {
        const Map<String, (String, String)> phrases = <String, (String, String)>{
          'ko': (
            '하루 ${FeatureAccess.freeDailyAnalysisCount}개',
            '영상마다 ${FeatureAccess.freeRefindCount}회',
          ),
          'en-US': (
            'up to ${FeatureAccess.freeDailyAnalysisCount} new videos a day',
            'find a shot again once',
          ),
          'ja': (
            '1日${FeatureAccess.freeDailyAnalysisCount}本',
            '動画ごとに${FeatureAccess.freeRefindCount}回',
          ),
        };
        for (final MapEntry<String, (String, String)> entry in phrases.entries) {
          final String description = File(
            'ios/fastlane/metadata/${entry.key}/description.txt',
          ).readAsStringSync();
          expect(description, contains(entry.value.$1), reason: entry.key);
          expect(description, contains(entry.value.$2), reason: entry.key);
        }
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
      '업데이트 안내는 나중에 뒤 3일, 설치 뒤 24시간 쉼 (#1045)': () {
        final DateTime now = DateTime(2030, 1, 10, 12);
        final DateTime old = DateTime(2030);
        bool isQuiet(Duration? sincePostponed, [DateTime? installedAt]) =>
            isUpdateQuiet(
              postponedAt: sincePostponed == null
                  ? null
                  : now.subtract(sincePostponed).toIso8601String(),
              installedAt: installedAt ?? old,
              now: now,
            );
        expect(isQuiet(null), isFalse);
        expect(isQuiet(const Duration(days: 2, hours: 23)), isTrue);
        expect(isQuiet(const Duration(days: 3)), isFalse);
        expect(isQuiet(const Duration(days: -1)), isFalse);
        expect(isQuiet(null, now.subtract(const Duration(hours: 23))), isTrue);
        expect(isQuiet(null, now.subtract(const Duration(hours: 24))), isFalse);
        final String record = toUpdateInstallRecord('0.90.0+170', old);
        expect(readUpdateInstalledAt(record, '0.90.0+170'), old);
        expect(readUpdateInstalledAt(record, '0.90.1+171'), isNull);
      },
    },
  );
}
