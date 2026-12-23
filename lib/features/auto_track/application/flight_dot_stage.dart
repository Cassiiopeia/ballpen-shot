import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_dot_scanner.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_dot_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_dot_types.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_feature_registration.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_progress_trimmer.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_track_check.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_track_selector.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball.dart';

/// 비행 공 점 추적 단계 (원본: F/flight_gt/tools/draft_track.py): 사라진 공이 확인된 타구마다
/// 정지 공 아래 여백까지의 위쪽 영역을 원본 해상도·30fps 간격으로 묶음마다 읽음 > 묶음마다 별도 isolate에서 추적(상태를 넘김)
/// 끝: 장면 컷, 임팩트 뒤 4초, 모든 가설 종료. 검사 탈락은 빈 목록
abstract final class FlightDotStage {
  // 한 번에 읽고 추적하는 순번 수
  static const int chunkSamples = 10;
  // 임팩트 앞에 읽는 순번 수 (임팩트 직후 순번의 배경 이웃 -8까지)
  static const int leadSamples = FlightDotSettings.backgroundReachFrames - 1;
  // 갈색(디봇) 판정에 파랑 평면을 넘기는 마지막 순번 (시작 탐색 + 여유)
  static const int lastBlueSample =
      leadSamples + FlightDotSettings.startSearchFrames + 4;
  // 영역 아래 여백 (px): 지면 경계 아래 응답 흐림 여유
  static const int areaBottomMarginPixels = 48;

  /// 사라진 공 하나 > 화면 점 (정규화, 시간순). 선으로 쓸 수 없으면 빈 목록
  static Future<List<TimedScreenPoint>> track({
    required VanishedBall ball,
    required SwingRegionSource regionSource,
    required SourceSize sourceSize,
    required SwingVideoInfo videoInfo,
    required AutoTrackRun run,
    required Duration chunkTimeout,
  }) async {
    final _SampleClock clock = _SampleClock(ball, videoInfo);
    if (clock.firstFrame < 0) return const <TimedScreenPoint>[];
    final int groundLimitRow =
        ball.y.round() + FlightDotSettings.groundMarginPixels;
    final PixelRegion area = PixelRegion(
      left: 0,
      top: 0,
      width: sourceSize.width,
      height: math.min(
        sourceSize.height,
        groundLimitRow + areaBottomMarginPixels,
      ),
    );
    final FlightDotScanner scanner = await _scan(
      FlightDotScanner((
        impactSample: leadSamples,
        referenceSample: leadSamples,
        ballX: ball.x,
        ballY: ball.y,
        groundLimitRow: groundLimitRow,
      )),
      clock,
      (List<int> frameIndices) => run.guard(
        regionSource.readRegionFrames(frameIndices, videoInfo, area),
        chunkTimeout,
      ),
    );
    return _toDrawablePoints(scanner, ball, clock, sourceSize);
  }

  /// 묶음마다 읽기 > 정합 > 추적(각각 별도 isolate), 추적하는 동안 다음 묶음의 읽기·정합을 미리 함 (#728), 추적이 끝나면 멈춤
  static Future<FlightDotScanner> _scan(
    FlightDotScanner initial,
    _SampleClock clock,
    Future<List<RegionFrame>> Function(List<int> frameIndices) read,
  ) async {
    FlightDotScanner scanner = initial;
    // 정합 상태는 묶음 순서대로 이어짐 (다음 준비는 앞 준비를 받은 뒤에만 시작)
    FlightFeatureRegistration registration = FlightFeatureRegistration(
      initial.setup.referenceSample,
    );
    Future<_PreparedChunk?> prepare(List<int> samples) async {
      final List<RegionFrame> frames = await read(clock.toFrames(samples));
      if (frames.length != samples.length) return null;
      // 정합 isolate 에는 밝기만 복사
      final (
        FlightFeatureRegistration next,
        List<Map<int, PlaneTransform>> added,
      ) = await tracedCompute(_registerChunk, (
        registration,
        samples,
        <GrayFrame>[for (final RegionFrame frame in frames) frame.brightness],
      ), workName: 'flightRegistration');
      return (
        registration: next,
        frames: <FlightScanFrame>[
          for (final (int position, RegionFrame frame) in frames.indexed)
            (
              sample: samples[position],
              brightness: frame.brightness,
              blue: samples[position] <= lastBlueSample ? frame.blue : null,
              transforms: added[position],
            ),
        ],
      );
    }

    Future<_PreparedChunk?>? prefetched;
    for (
      int start = 0;
      start <= clock.lastSample && !scanner.isFinished;
      start += chunkSamples
    ) {
      final _PreparedChunk? current =
          await (prefetched ?? prepare(clock.chunkFrom(start)));
      prefetched = null;
      if (current == null) break;
      registration = current.registration;
      // 다음 묶음 미리 준비 (실패·취소는 다음 차례에서 기다릴 때 전달)
      final List<int> nextSamples = clock.chunkFrom(start + chunkSamples);
      if (nextSamples.isNotEmpty) prefetched = prepare(nextSamples)..ignore();
      scanner = await tracedCompute(_addChunk, (
        scanner,
        current.frames,
      ), workName: 'flightDots');
    }
    // 쓰지 않는 미리 준비: 끝날 때까지 기다림 (다음 단계의 디코더 사용·isolate 와 겹치지 않게, 실패는 결과에 영향 없음)
    await prefetched?.then((_) {}, onError: (Object _) {});
    return scanner;
  }

  /// 별도 isolate: 묶음 순서대로 정합 > 다음 상태, 장마다 새로 정해진 변환
  static (FlightFeatureRegistration, List<Map<int, PlaneTransform>>)
  _registerChunk(
    (FlightFeatureRegistration, List<int>, List<GrayFrame>) input,
  ) {
    final (
      FlightFeatureRegistration registration,
      List<int> samples,
      List<GrayFrame> brightnessFrames,
    ) = input;
    final List<Map<int, PlaneTransform>> added = <Map<int, PlaneTransform>>[];
    for (final (int position, GrayFrame brightness)
        in brightnessFrames.indexed) {
      final Set<int> known = registration.transforms.keys.toSet();
      registration.add(samples[position], brightness);
      added.add(<int, PlaneTransform>{
        for (final MapEntry<int, PlaneTransform> entry
            in registration.transforms.entries)
          if (!known.contains(entry.key)) entry.key: entry.value,
      });
    }
    return (registration, added);
  }

  /// 선택 경로 검사 > 단조 진행·연속 앞부분 > 다시 검사 > 정규화 화면 점, 탈락이면 빈 목록 (결과 한 줄 기록)
  static List<TimedScreenPoint> _toDrawablePoints(
    FlightDotScanner scanner,
    VanishedBall ball,
    _SampleClock clock,
    SourceSize sourceSize,
  ) {
    // 전체 경로 먼저 검사 (잘라낸 앞부분만 보면 끝 방향 기각 근거가 사라짐)
    final SelectedFlightTrack found = scanner.selectTrack();
    // 밀도는 정리 뒤 경로로만 (긴 빈 칸 뒤 잡음 꼬리가 공 경로 밀도를 깎음, #238)
    final String? foundRejection = _findRejection(
      scanner,
      found,
      ball,
      clock,
      sourceSize,
      isDensityChecked: false,
    );
    // 단조 진행이 깨지거나 빈 칸이 긴 뒤쪽(공 소실 뒤 잡음·흙 조각 고리·끝 꺾임)은 버리고 남은 점 수·밀도 다시 검사
    final SelectedFlightTrack selected = FlightProgressTrimmer.trim(found);
    final List<TimedScreenPoint> points = _toScreenPoints(
      scanner,
      selected,
      clock,
      sourceSize,
    );
    final String? rejection =
        foundRejection ??
        _findRejection(scanner, selected, ball, clock, sourceSize);
    // 경로 첫·끝 순번 (임팩트 기준 +순번)
    final String span = selected.points.isEmpty
        ? '-'
        : '+${selected.points.first.frameIndex - leadSamples}'
              '..+${selected.points.last.frameIndex - leadSamples}';
    final double areaFrames =
        scanner.computedPixelCount / (sourceSize.width * sourceSize.height);
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'flight dots : departure=${ball.departureFrame}'
      ' points=${points.length}/${found.points.length}'
      ' samples=$span read=${scanner.lastSample + 1}'
      ' areaFrames=${areaFrames.toStringAsFixed(1)}'
      ' score=${selected.score.toStringAsFixed(1)} debris=${selected.isDebris}'
      ' cut=${scanner.cutSample} result=${rejection ?? 'drawn'}',
    );
    return rejection == null ? points : const <TimedScreenPoint>[];
  }

  /// 경로 하나 검사 > 기각 사유 (채택이면 null)
  static String? _findRejection(
    FlightDotScanner scanner,
    SelectedFlightTrack track,
    VanishedBall ball,
    _SampleClock clock,
    SourceSize sourceSize, {
    bool isDensityChecked = true,
  }) => FlightTrackCheck.findRejection(
    track,
    _toScreenPoints(scanner, track, clock, sourceSize),
    ballX: ball.x / sourceSize.width,
    ballY: ball.y / sourceSize.height,
    ballReferenceX: ball.x,
    ballReferenceY: ball.y,
    frameAspectRatio: sourceSize.width / sourceSize.height,
    isDensityChecked: isDensityChecked,
  );

  /// 경로 점(기준 좌표) > 정규화 화면 점
  static List<TimedScreenPoint> _toScreenPoints(
    FlightDotScanner scanner,
    SelectedFlightTrack track,
    _SampleClock clock,
    SourceSize sourceSize,
  ) => <TimedScreenPoint>[
    for (final LinkedFlightDot point in track.points)
      _toScreenPoint(
        point.frameIndex,
        scanner.toFramePoint(point.frameIndex, point.dot.x, point.dot.y),
        clock,
        sourceSize,
      ),
  ];

  /// 순번·프레임 좌표(px) > 시각·정규화 화면 점
  static TimedScreenPoint _toScreenPoint(
    int sample,
    ({double x, double y}) framePoint,
    _SampleClock clock,
    SourceSize sourceSize,
  ) => (
    timeSeconds: clock.toSeconds(sample),
    x: framePoint.x / sourceSize.width,
    y: framePoint.y / sourceSize.height,
  );

  /// 별도 isolate: 묶음 순서대로 추가 > 추적 상태 반환
  static FlightDotScanner _addChunk(
    (FlightDotScanner, List<FlightScanFrame>) input,
  ) {
    final (FlightDotScanner scanner, List<FlightScanFrame> frames) = input;
    for (final FlightScanFrame frame in frames) {
      scanner.add(frame);
    }
    return scanner;
  }
}

/// 추적 직전 상태의 묶음: 정합을 마친 상태와 변환이 붙은 영역들
typedef _PreparedChunk = ({
  FlightFeatureRegistration registration,
  List<FlightScanFrame> frames,
});

/// 추적 순번 <-> 영상 프레임: 순번 0 = 임팩트 앞 leadSamples 순번, 간격 = 영상 fps / 30 (반올림)
class _SampleClock {
  _SampleClock(VanishedBall ball, this.videoInfo)
    : frameStep = math.max(
        1,
        (videoInfo.framesPerSecond / FlightDotSettings.sampledFramesPerSecond)
            .round(),
      ) {
    firstFrame = ball.departureFrame - FlightDotStage.leadSamples * frameStep;
    // 임팩트 뒤 최대 추적 길이 + 배경 이웃까지, 영상 끝 안
    lastSample = math.min(
      (videoInfo.totalFrameCount - 1 - firstFrame) ~/ frameStep,
      FlightDotStage.leadSamples +
          FlightDotSettings.maximumTrackFrames +
          FlightDotSettings.backgroundReachFrames,
    );
  }

  final SwingVideoInfo videoInfo;
  final int frameStep;
  late final int firstFrame;
  late final int lastSample;

  int toFrame(int sample) => firstFrame + sample * frameStep;

  List<int> toFrames(List<int> samples) => samples.map(toFrame).toList();

  /// 시작 순번부터 한 묶음의 순번 (마지막 순번을 넘으면 빈 목록)
  List<int> chunkFrom(int start) => <int>[
    for (
      int sample = start;
      sample <= math.min(lastSample, start + FlightDotStage.chunkSamples - 1);
      sample++
    )
      sample,
  ];

  double toSeconds(int sample) => toFrame(sample) / videoInfo.framesPerSecond;
}
