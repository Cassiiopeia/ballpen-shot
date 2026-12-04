import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/address_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_flight_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_shot_decider.dart';

/// 판정 전 사건 하나 (원본 decide_video pool 항목): 창·구간 사건, 창 사건 여부, 비행 추적, 판정 입력
typedef BallModelShot = ({
  AddressWindowEvent windowEvent,
  bool isWindowEvent,
  BallFlightTrack flight,
  BallModelEvent signals,
});

/// 판정 전 사건 공통: 사건 만들기, 같은 사건 교체 기준, 비행 추적, 버림 로그
abstract final class BallModelShots {
  static BallModelShot toShot(
    AddressWindowEvent windowEvent,
    BallFlightTrack flight, {
    required bool isWindowEvent,
  }) => (
    windowEvent: windowEvent,
    isWindowEvent: isWindowEvent,
    flight: flight,
    signals: BallModelEvent(
      departureFrame: windowEvent.event.departureFrame,
      restScore: windowEvent.event.score,
      soundScore: windowEvent.soundScore,
      flight: flight.summary,
    ),
  );

  /// 같은 사건 교체 기준: (소리 있음, 비행 있음) 이 더 큼
  static bool hasStrongerSignals(BallModelShot candidate, BallModelShot kept) {
    final BallModelEvent first = candidate.signals, second = kept.signals;
    if (first.hasSound != second.hasSound) return first.hasSound;
    return first.hasFlight && !second.hasFlight;
  }

  /// 이탈 -2 프레임 정지 공에서 비행 추적
  static Future<BallFlightTrack> trackFlight(
    BallModelReader reader,
    BallModelRuntime runtime,
    AddressWindowEvent windowEvent,
  ) => reader.run.timeStage(
    'modelFlight',
    () => BallFlightModelStage.track(
      reader,
      runtime,
      departureFrame: windowEvent.event.departureFrame,
      referenceRest: windowEvent.restPointAt(
        windowEvent.event.departureFrame +
            BallModelSettings.flightReferenceOffset,
      ),
    ),
  );

  static void logDropped(AddressWindowEvent windowEvent) => AppLogger.info(
    autoTrackAnalyzeLogTag,
    'model event : departure frame ${windowEvent.event.departureFrame} > dropped (ball remaining)',
  );

  /// 정지 공 작업 구간 계획량: frameCount 장 x (보정 회색 읽기 + 컬러 읽기 + 크롭 추론 1회) + 5장마다 거친 추론
  static int addressWorkUnits(int frameCount) =>
      frameCount * 3 + frameCount ~/ BallModelSettings.coarseFrameStride;

  /// 비행 작업 구간 계획량: 사건 하나 타일 추론 80~340회 + 컬러 읽기 50~80장 (PC 튜닝 10편 평균 약 280), 다르면 다음 구간 시작 때 맞춤
  static const int flightWorkUnits = 280;

  /// count 개 중 done 번째 작업 구간 시작: [start, end] 를 count 등분한 한 칸을 plannedUnits 작업으로 채움
  static void beginNthWork(
    AutoTrackRun run,
    AutoTrackStage stage, {
    required double start,
    required double end,
    required int done,
    required int count,
    required int plannedUnits,
  }) => run.beginWork(
    stage,
    start: progressBetween(start, end, done / count),
    end: progressBetween(start, end, (done + 1) / count),
    plannedUnits: plannedUnits,
  );

  static double progressBetween(double start, double end, double share) =>
      start + (end - start) * share;
}
