import 'dart:typed_data';

import 'flight_beam_linker.dart';
import 'flight_dot_finder.dart';
import 'flight_dot_response.dart';
import 'flight_dot_settings.dart';
import 'flight_dot_types.dart';
import 'flight_feature_registration.dart';
import 'flight_progress_trimmer.dart';
import 'flight_search_area_planner.dart';
import 'flight_track_selector.dart';
import 'gray_frame.dart';
import 'plane_transform.dart';
import 'region_frame.dart';
import 'scene_cut_detector.dart';

/// 저장한 응답 한 조각 (정지 물체 판정용)
typedef _StoredResponse = ({PixelRegion area, Int8List levels});

/// 비행 공 점 추적 (시간 순서대로 영역을 넣음, 상태를 들고 isolate 사이를 오감)
/// 영역마다: 장면 컷 확인 > 카메라 변환(코너 정합 사슬) > 8장 뒤 프레임의 점 응답 > 후보(12장 전 같은 자리 응답이면 정지 물체) > 빔 추적
/// 응답 계산 범위: 시작 탐색 구간은 영역 전체, 그 뒤는 살아 있는 가설의 문 주변만
class FlightDotScanner {
  FlightDotScanner(this.setup)
    : _camera = FlightFeatureRegistration(setup.referenceSample),
      _trackers = <FlightBeamTracker>[
        FlightBeamTracker(
          ballX: setup.ballX,
          ballY: setup.ballY,
          impactFrame: setup.impactSample,
        ),
      ];

  // 시작 탐색 뒤 응답을 계산해 주는 추적기 수 (경로 점수 상위)
  static const int leadingTrackerCount = 4;

  final FlightScanSetup setup;
  // 정지 물체를 걸러 확정된 후보 (기준 좌표)
  final Map<int, List<FlightDot>> candidatesByFrame = <int, List<FlightDot>>{};
  // 새 장면이 시작된 순번 (그 앞까지만 추적)
  int? cutSample;
  int lastSample = -1;
  // 응답을 계산한 화소 수 합 (비용 기록)
  int computedPixelCount = 0;
  final FlightFeatureRegistration _camera;
  final List<FlightBeamTracker> _trackers;
  final Map<int, GrayFrame> _frames = <int, GrayFrame>{};
  final Map<int, GrayFrame> _blueFrames = <int, GrayFrame>{};
  final Map<int, List<_StoredResponse>> _storedResponses =
      <int, List<_StoredResponse>>{};

  int get _lastCandidateSample =>
      setup.impactSample + FlightDotSettings.maximumTrackFrames;
  int get _startSearchEndSample =>
      setup.impactSample + FlightDotSettings.startSearchFrames;
  int get _lastScannedSample =>
      lastSample - FlightDotSettings.backgroundReachFrames;

  /// 더 읽을 필요 없음: 장면 컷, 최대 길이, 시작 탐색 뒤 모든 추적 종료, 또는 선택 경로가 놓침 상한을 넘겨 끝남
  bool get isFinished {
    if (cutSample != null || _lastScannedSample >= _lastCandidateSample) {
      return true;
    }
    if (_lastScannedSample <= _startSearchEndSample) return false;
    if (_trackers.every((FlightBeamTracker tracker) => tracker.isTerminated)) {
      return true;
    }
    // 끝난 경로는 더 자라지 않음 > 살아 있는 경로만 보고 판단
    final List<LinkedFlightDot> best = _pickBest(<FlightLink>[
      for (final FlightBeamTracker tracker in _trackers) tracker.link,
    ]).points;
    return best.isNotEmpty &&
        best.last.frameIndex + FlightDotSettings.maximumConsecutiveMisses <
            _lastScannedSample;
  }

  /// 영역 한 장 추가 (장면 컷 뒤는 버림)
  void add(FlightScanFrame frame) {
    if (cutSample != null) return;
    final GrayFrame? previous = _frames[lastSample];
    if (previous != null &&
        frame.sample > setup.impactSample &&
        SceneCutDetector.findFirstCut(<GrayFrame>[
              previous,
              frame.brightness,
            ], fromIndex: 0) !=
            null) {
      cutSample = frame.sample;
      return;
    }
    lastSample = frame.sample;
    _frames[frame.sample] = frame.brightness;
    if (frame.blue != null) _blueFrames[frame.sample] = frame.blue!;
    _camera.add(frame.sample, frame.brightness);
    _scanSample(_lastScannedSample);
    _evict();
  }

  /// 살아 있는 경로 중 최고 점수. 놓침 상한으로 끝난 경로가 앞부분 정리 뒤 같거나 늦은 순번까지 이어지면 그 경로 (#238)
  /// 공을 놓친 뒤 잡음 점으로 이어 간 경로만 살아남아 공 경로를 덮는 경우
  SelectedFlightTrack selectTrack() {
    final SelectedFlightTrack live = _pickBest(<FlightLink>[
      for (final FlightBeamTracker tracker in _trackers) tracker.link,
    ]);
    final SelectedFlightTrack retired = _pickBest(<FlightLink>[
      for (final FlightBeamTracker tracker in _trackers) ?tracker.retiredLink,
    ]);
    if (retired.points.isEmpty) return live;
    return _lastTrimmedFrame(retired) >= _lastTrimmedFrame(live)
        ? retired
        : live;
  }

  /// 앞부분 정리(단조 진행·연속) 뒤 마지막 순번 (빈 경로는 -1)
  static int _lastTrimmedFrame(SelectedFlightTrack track) {
    final List<LinkedFlightDot> points = FlightProgressTrimmer.trim(
      track,
    ).points;
    return points.isEmpty ? -1 : points.last.frameIndex;
  }

  SelectedFlightTrack _pickBest(List<FlightLink> links) =>
      FlightTrackSelector.pickBest(
        links,
        ballX: setup.ballX,
        ballY: setup.ballY,
        impactFrame: setup.impactSample,
      );

  /// 순번별 기준 좌표 > 프레임 좌표 변환
  Map<int, PlaneTransform> get transforms => _camera.transforms;

  /// 기준 좌표 점 > 그 순번 프레임의 영역 좌표
  ({double x, double y}) toFramePoint(int sample, double x, double y) =>
      (transforms[sample] ?? PlaneTransform.identity).apply(x, y);

  /// 순번 하나: 계산 영역마다 점 응답 > 후보 > 응답 저장 > 추적기 한 걸음 (시작 탐색 끝에서 다중 시작)
  void _scanSample(int sample) {
    if (sample <= setup.impactSample || sample > _lastCandidateSample) return;
    final GrayFrame? current = _frames[sample];
    final PlaneTransform? currentTransform = transforms[sample];
    if (current == null || currentTransform == null) return;
    final PlaneTransform currentToReference = currentTransform.inverted;
    final List<BackgroundNeighbor> neighbors = <BackgroundNeighbor>[
      for (final int offset in FlightDotSettings.backgroundFrameOffsets)
        if (_frames[sample + offset] != null &&
            transforms[sample + offset] != null)
          (
            frame: _frames[sample + offset]!,
            currentToNeighbor: transforms[sample + offset]!.after(
              currentToReference,
            ),
          ),
    ];
    final List<ResponsePeak> peaks = <ResponsePeak>[];
    final List<_StoredResponse> stored = <_StoredResponse>[];
    for (final FlightSearchArea area in _planAreas(sample, current)) {
      final Float32List? response = FlightDotResponse.measure(
        current,
        neighbors,
        area.computed,
      );
      if (response == null) continue;
      computedPixelCount += area.computed.width * area.computed.height;
      peaks.addAll(
        FlightDotFinder.findPeaks(
          response,
          area.computed,
          area.core,
          setup.groundLimitRow,
        ),
      );
      stored.add((
        area: area.computed,
        levels: FlightDotFinder.storeResponse(response),
      ));
    }
    candidatesByFrame[sample] = <FlightDot>[
      for (final ResponsePeak peak in FlightDotFinder.keepStrongest(peaks))
        ?_toCandidate(sample, peak, current, currentToReference),
    ];
    _storedResponses[sample] = stored;
    _stepTrackers(sample);
  }

  /// 시작 탐색 구간은 지면 경계 위 영역 전체, 그 뒤는 가설의 문 주변
  List<FlightSearchArea> _planAreas(int sample, GrayFrame current) {
    if (sample <= _startSearchEndSample) {
      final PixelRegion whole = PixelRegion(
        left: 0,
        top: 0,
        width: current.width,
        height: current.height,
      );
      return <FlightSearchArea>[(computed: whole, core: whole)];
    }
    return FlightSearchAreaPlanner.plan(
      gates: <GateCircle>[
        for (final FlightBeamTracker tracker in _leadingTrackers())
          ...tracker.gatesAt(sample),
      ],
      referenceToFrame: transforms[sample]!,
      frameWidth: current.width,
      frameHeight: current.height,
      groundLimitRow: setup.groundLimitRow,
    );
  }

  /// 응답을 계산해 줄 추적기: 살아 있는 것 중 지금 경로 점수 상위 (나머지는 후보를 못 받아 놓침으로 끝남)
  List<FlightBeamTracker> _leadingTrackers() {
    final List<(double, FlightBeamTracker)> ranked =
        <(double, FlightBeamTracker)>[
          for (final FlightBeamTracker tracker in _trackers)
            if (!tracker.isTerminated && tracker.link.points.isNotEmpty)
              (
                FlightTrackSelector.evaluate(
                  tracker.link.points,
                  setup.ballX,
                  setup.ballY,
                  setup.impactSample,
                ).$1,
                tracker,
              ),
        ]..sort(
          (
            (double, FlightBeamTracker) first,
            (double, FlightBeamTracker) second,
          ) => second.$1.compareTo(first.$1),
        );
    return <FlightBeamTracker>[
      for (final (double, FlightBeamTracker) entry in ranked.take(
        leadingTrackerCount,
      ))
        entry.$2,
    ];
  }

  /// 봉우리 > 기준 좌표 후보 (12장 전 같은 자리에 같은 부호 응답이 남았으면 정지 물체: null)
  FlightDot? _toCandidate(
    int sample,
    ResponsePeak peak,
    GrayFrame current,
    PlaneTransform currentToReference,
  ) {
    final ({double x, double y}) reference = currentToReference.apply(
      peak.x.toDouble(),
      peak.y.toDouble(),
    );
    final GrayFrame? blue = _blueFrames[sample];
    final FlightDot dot = (
      x: reference.x,
      y: reference.y,
      response: peak.response,
      brownness: blue == null
          ? 0
          : FlightDotFinder.measureBrownness(
              current,
              blue,
              peak.x.toDouble(),
              peak.y.toDouble(),
            ),
    );
    return _hasEarlierResponse(sample, dot) ? null : dot;
  }

  bool _hasEarlierResponse(int sample, FlightDot dot) {
    final int earlier = sample - FlightDotSettings.staticCheckOffset;
    final ({double x, double y}) point = toFramePoint(earlier, dot.x, dot.y);
    return (_storedResponses[earlier] ?? const <_StoredResponse>[]).any(
      (_StoredResponse piece) => FlightDotFinder.hasSameSignResponse(
        piece.levels,
        piece.area,
        point.x,
        point.y,
        dot.response,
      ),
    );
  }

  /// 모든 추적기 한 걸음, 시작 탐색 마지막 순번에서 시작 후보마다 추적기 추가 (지난 후보 다시 넣음)
  void _stepTrackers(int sample) {
    for (final FlightBeamTracker tracker in _trackers) {
      tracker.step(sample, candidatesByFrame[sample]!);
    }
    if (sample != _startSearchEndSample) return;
    for (final FlightSeed seed in FlightTrackSelector.collectStarts(
      candidatesByFrame,
      setup.ballX,
      setup.ballY,
      setup.impactSample,
    )) {
      final FlightBeamTracker tracker = FlightBeamTracker(
        ballX: setup.ballX,
        ballY: setup.ballY,
        impactFrame: setup.impactSample,
        seed: seed,
        beamWidth: FlightDotSettings.startBeamWidth,
      );
      for (int replay = seed.frameIndex + 1; replay <= sample; replay++) {
        tracker.step(replay, candidatesByFrame[replay] ?? const <FlightDot>[]);
      }
      _trackers.add(tracker);
    }
  }

  /// 더는 쓰지 않는 영역·응답 버림 (배경 이웃 범위, 정지 판정 간격)
  void _evict() {
    final int oldestFrame =
        lastSample - 2 * FlightDotSettings.backgroundReachFrames;
    _frames.removeWhere((int sample, _) => sample < oldestFrame);
    _blueFrames.removeWhere((int sample, _) => sample < oldestFrame);
    final int oldestResponse =
        _lastScannedSample - FlightDotSettings.staticCheckOffset;
    _storedResponses.removeWhere((int sample, _) => sample < oldestResponse);
  }
}
