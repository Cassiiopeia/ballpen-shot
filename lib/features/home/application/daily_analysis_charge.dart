import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';

/// 새 영상의 하루 분석 수: 분석 시작 때 셈, 실패·타구 0개면 돌려줌 (#788)
/// 사용자 취소는 돌려주지 않음. 센 것 하나에 돌려줌 한 번, 돌려준 샷은 다음 시작 때 다시 셈
class DailyAnalysisCharge {
  const DailyAnalysisCharge(this._ref);

  final Ref _ref;

  ShotAnalysisRecorder get _recorder => _ref.read(shotAnalysisRecorderProvider);

  Shot? _findShot(String shotId) =>
      _ref.read(shotLibraryProvider).value?.findShot(shotId);

  /// 분석 시작: 아직 세지 않은 새 영상이면 한 번 더함
  Future<void> charge(String shotId) async {
    if (!(_findShot(shotId)?.isDailyAnalysisUncounted ?? false)) return;
    final DailyAnalysisCountNotifier count = _ref.read(
      dailyAnalysisCountProvider.notifier,
    );
    await count.restored;
    count.refresh();
    // 표시를 먼저 남김: 도중에 꺼져도 두 번 세지 않음
    await _recorder.recordDailyCounted(
      shotId,
      _ref.read(dailyAnalysisCountProvider).day,
    );
    await count.add();
  }

  /// 분석 끝·실패: 돌려줄 수 있는 샷이면 확정, 결과가 없으면 센 날의 수에서 뺌
  Future<void> settle(String shotId, {required bool hasResult}) async {
    final DateTime? countedDay = _findShot(shotId)?.dailyCountedDay;
    if (countedDay == null) return;
    // 표시를 먼저 지움: 도중에 꺼져도 두 번 돌려주지 않음
    await _recorder.recordDailySettled(shotId, isRefunded: !hasResult);
    if (hasResult) return;
    await _ref.read(dailyAnalysisCountProvider.notifier).refund(countedDay);
  }
}
