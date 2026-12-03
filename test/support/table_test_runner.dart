import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

/// 확인 행 묶음: 행 이름 > 확인 본문
typedef TestRows = Map<String, FutureOr<void> Function()>;

/// 여러 확인 행을 시험 1건으로 실행 (실패하면 행 이름을 붙임, 시험 수 예산 #109)
void testRows(String description, TestRows rows, {Timeout? timeout}) {
  test(description, () => runRows(rows), timeout: timeout);
}

/// 행을 순서대로 실행 > 처음 실패한 행의 이름과 원인을 보고
Future<void> runRows(TestRows rows) async {
  for (final MapEntry<String, FutureOr<void> Function()> row in rows.entries) {
    try {
      await row.value();
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        TestFailure('행 "${row.key}" 실패\n$error'),
        stackTrace,
      );
    }
  }
}
