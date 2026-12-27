import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/application/auto_trim_setting.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

final shotAnalysisRecorderProvider = Provider<ShotAnalysisRecorder>(
  ShotAnalysisRecorder.new,
);

/// 샷 분석 기록 변경: 요청, 시작, 시작 되돌리기, 도중 꺼짐, 끝, 실패, 지우기, 적용 대기 타구 버리기, 판단값 저장
/// 판단값 외에는 편집 저장과 같은 저장 경로(최신 샷에 적용)를 거침, 삭제된 샷은 건너뜀
class ShotAnalysisRecorder {
  const ShotAnalysisRecorder(this._ref);

  final Ref _ref;

  /// 다시 분석 요청: 분석 기록을 pending(시도 0회)으로, shouldReplaceFlights면 끝날 때 궤적 교체
  Future<void> recordRequested(
    String shotId, {
    bool shouldReplaceFlights = false,
  }) => _changeShot(
    'analysis requested',
    shotId,
    (Shot latestShot, _) => latestShot.withAnalysisRequested(
      shouldReplaceFlights: shouldReplaceFlights,
    ),
  );

  Future<void> recordStarted(String shotId) => _changeShot(
    'analysis started',
    shotId,
    (Shot latestShot, _) => latestShot.withAnalysisStarted(),
  );

  /// 시작 횟수 되돌리기: 샷 처리와 무관한 종료(앱 업데이트·설치, 사용자 종료)로 끊긴 시도는 세지 않음
  Future<void> recordAttemptReverted(String shotId) => _changeShot(
    'analysis attempt reverted',
    shotId,
    (Shot latestShot, _) => latestShot.withAnalysisAttemptReverted(),
  );

  /// 분석 도중 앱이 꺼짐: 꺼진 횟수 +1 (직전 실행의 분석 중 표식으로 판단)
  Future<void> recordInterrupted(String shotId) => _changeShot(
    'analysis interrupted',
    shotId,
    (Shot latestShot, _) => latestShot.withAnalysisInterrupted(),
  );

  /// 거듭 꺼져 멈춘 샷 이어 하기 (#526)
  Future<void> recordPausedResumed(String shotId) => _changeShot(
    'analysis paused resumed',
    shotId,
    (Shot latestShot, _) => latestShot.withAnalysisPausedResumed(),
  );

  /// 확인된 타구는 저장된 궤적이 없거나 교체 요청일 때 궤적이 되고, 아니면 적용 대기로 남음 (방식 결과 키·걸린 시간은 정보 보기용), 자동 자르기 설정이 켜져 있으면 처음 타구에 자동 구간
  Future<void> recordFinished(
    String shotId, {
    required List<BallFlight> confirmedFlights,
    required int possibleShotCount,
    String? methodKey,
    int? elapsedMilliseconds,
  }) async {
    final bool shouldAutoTrim = await _ref.read(autoTrimSettingProvider.future);
    await _changeShot(
      'analysis finished',
      shotId,
      (Shot latestShot, DateTime now) => latestShot.withAnalysisFinished(
        confirmedFlights: confirmedFlights,
        possibleShotCount: possibleShotCount,
        now: now,
        methodKey: methodKey,
        elapsedMilliseconds: elapsedMilliseconds,
        shouldAutoTrim: shouldAutoTrim,
      ),
    );
  }

  Future<void> recordFailed(String shotId, FailureReason reason) => _changeShot(
    'analysis failed',
    shotId,
    (Shot latestShot, DateTime now) =>
        latestShot.withAnalysisFailed(failureReasonName: reason.name, now: now),
  );

  /// 하루 분석 수에 센 샷으로 표시 (countedDay: 센 날, 결과가 없으면 돌려줄 근거)
  Future<void> recordDailyCounted(String shotId, DateTime countedDay) =>
      _changeShot(
        'daily count marked',
        shotId,
        (Shot latestShot, _) => latestShot.copyWith(
          isDailyAnalysisUncounted: false,
          dailyCountedDay: () => countedDay,
        ),
      );

  /// 센 것 확정, 돌려주면 다시 '세지 않은 새 영상'
  Future<void> recordDailySettled(String shotId, {required bool isRefunded}) =>
      _changeShot(
        'daily count settled',
        shotId,
        (Shot latestShot, _) => latestShot.copyWith(
          isDailyAnalysisUncounted: isRefunded,
          dailyCountedDay: () => null,
        ),
      );

  /// 타구 다시 찾기 요청: 결과가 나오면 셈
  Future<void> recordRefindRequested(String shotId) => _changeShot(
    'refind requested',
    shotId,
    (Shot latestShot, _) => latestShot.copyWith(isRefindPending: true),
  );

  /// 편집 화면 안 분석(치는 순간 지정)이 타구를 찾음 (대기열 분석은 recordFinished 가 셈)
  Future<void> recordRefindResult(String shotId) async {
    if (!(_findShot(shotId)?.isRefindPending ?? false)) return;
    await _changeShot(
      'refind used',
      shotId,
      (Shot latestShot, _) => latestShot.withRefindResult(),
    );
  }

  /// 분석 취소: 기록을 지워 다시 예약되지 않게 함 (고른 구간은 남김)
  Future<void> clearAnalysis(String shotId) => _changeShot(
    'analysis cleared',
    shotId,
    (Shot latestShot, _) => latestShot.withAnalysisCleared(),
  );

  /// 답한 적용 대기 타구(적용·닫기) 제거 (적용 대기가 없으면 기록하지 않음)
  Future<void> discardPendingFlights(
    String shotId,
    List<BallFlight> answeredFlights,
  ) async {
    final ShotAnalysis? analysis = _findShot(shotId)?.analysis;
    if (analysis == null || analysis.pendingFlights.isEmpty) return;
    await _changeShot(
      'pending flights discarded',
      shotId,
      (Shot latestShot, _) => latestShot.copyWith(
        analysis: () =>
            latestShot.analysis?.withoutPendingFlights(answeredFlights),
      ),
    );
  }

  /// 분석 판단값 파일 교체 (#69): 저장 실패는 경고 로그만 (분석 기록·결과에 영향 없음)
  Future<void> recordJudgement(
    String shotId,
    Map<String, Object?> judgementJson,
  ) async {
    if (_findShot(shotId) == null) return;
    try {
      await _ref
          .read(shotRepositoryProvider)
          .saveAnalysisJudgement(shotId, judgementJson);
    } catch (error) {
      AppLogger.warning(
        'shot analysis judgement',
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  Shot? _findShot(String shotId) =>
      _ref.read(shotLibraryProvider).value?.findShot(shotId);

  Future<void> _changeShot(
    String changeName,
    String shotId,
    ShotChange change,
  ) async {
    if (_findShot(shotId) == null) return;
    await _ref
        .read(shotLibraryProvider.notifier)
        .updateShot(changeName, shotId, change);
  }
}
