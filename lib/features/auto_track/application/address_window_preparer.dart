import 'dart:async';
import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';

import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/address_window_registration.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_event_finder.dart';

/// 창 준비 결과: 소리 시각(영상 시간축, 초, 구간이면 첫 프레임 시각), 창 프레임 번호, 허용 이탈 프레임 범위, 지면 보정 변환(기준 > 프레임)
typedef AddressWindowPlan = ({
  double soundSeconds,
  List<int> frames,
  ({int first, int last}) allowed,
  List<PlaneTransform> transforms,
});

/// 어드레스 창 준비: 창 프레임 > 저해상도 회색 > 지면 보정(별도 isolate)
/// 창마다 독립 계산이라 다음 창 하나를 미리 준비해 지금 창의 컬러 읽기·추론과 겹침 (결과 같음)
class AddressWindowPreparer {
  AddressWindowPreparer(this.reader);

  // 원본과 같이 창 프레임이 이보다 적으면 건너뜀
  static const int minimumWindowFrames = 10;

  final BallModelReader reader;
  // 창 순번 > 미리 시작한 준비
  final Map<int, Future<AddressWindowPlan?>> _pendingByWindow =
      <int, Future<AddressWindowPlan?>>{};

  /// 창 준비 결과 (미리 시작했으면 그것, 프레임이 모자라면 null)
  Future<AddressWindowPlan?> take(int window, double soundSeconds) =>
      _pendingByWindow.remove(window) ?? _prepare(soundSeconds);

  /// 창 준비를 미리 시작 (이미 시작했으면 그대로)
  void prefetch(int window, double soundSeconds) =>
      _prefetchWith(window, () => _prepare(soundSeconds));

  /// 정해진 프레임 구간 준비 결과 (미리 시작했으면 그것, 프레임이 모자라면 null, 기준 = 첫 프레임)
  Future<AddressWindowPlan?> takeFrames(
    int key,
    List<int> frames,
    ({int first, int last}) allowed,
  ) => _pendingByWindow.remove(key) ?? _prepareFrames(frames, allowed);

  /// 정해진 프레임 구간 준비를 미리 시작
  void prefetchFrames(
    int key,
    List<int> frames,
    ({int first, int last}) allowed,
  ) => _prefetchWith(key, () => _prepareFrames(frames, allowed));

  void _prefetchWith(int key, Future<AddressWindowPlan?> Function() prepare) {
    if (_pendingByWindow.containsKey(key)) return;
    final Future<AddressWindowPlan?> pending = prepare();
    // 앞 창 실패로 기다리지 않게 되는 준비의 실패는 버림 (기다리면 그대로 전달)
    unawaited(pending.then<void>((_) {}, onError: (Object _) {}));
    _pendingByWindow[key] = pending;
  }

  Future<AddressWindowPlan?> _prepare(double soundSeconds) {
    final double framesPerSecond = reader.videoInfo.framesPerSecond;
    final int center = (soundSeconds * framesPerSecond).round();
    final ({int first, int last}) allowed =
        RestBallEventFinder.findAllowedDepartureRange(center, framesPerSecond);
    return _prepareFrames(
      _windowFrames(center, allowed.last),
      allowed,
      soundSeconds: soundSeconds,
    );
  }

  /// 프레임 > 저해상도 회색 > 지면 보정 (별도 isolate)
  Future<AddressWindowPlan?> _prepareFrames(
    List<int> frames,
    ({int first, int last}) allowed, {
    double? soundSeconds,
  }) async {
    if (frames.length < minimumWindowFrames) return null;
    return (
      soundSeconds:
          soundSeconds ?? frames.first / reader.videoInfo.framesPerSecond,
      frames: frames,
      allowed: allowed,
      transforms: await tracedCompute(AddressWindowRegistration.register, (
        motionFrames: await reader.readMotionFrames(frames),
        motionScale: BallModelReader.motionScale,
      ), workName: 'addressRegister'),
    );
  }

  /// 창 프레임: 첫 = max(1, 중심 - 1.5s), 끝 = min(영상 끝, 중심 + 1.0s, 허용 끝 + 재등장 확인 + 이웃 2장)
  List<int> _windowFrames(int center, int allowedLast) {
    final double framesPerSecond = reader.videoInfo.framesPerSecond;
    final int first = math.max(
      BallModelSettings.firstReadableFrame,
      center -
          (BallModelSettings.windowBeforeSeconds * framesPerSecond).round(),
    );
    final int last = math.min(
      reader.lastFrame,
      math.min(
        center +
            (BallModelSettings.windowAfterSeconds * framesPerSecond).round(),
        allowedLast + BallModelSettings.returnFrames + 2,
      ),
    );
    return <int>[for (int frame = first; frame <= last; frame++) frame];
  }
}
