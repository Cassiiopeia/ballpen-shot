import 'dart:async';

import 'package:ballpen_shot/features/editor/application/flight_landing_completion.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 편집 타구 착지 자동 완성 실행 (#326): 타구 목록 바뀜 > 잠깐 기다림 > 대상 타구마다 맞춤 > 그 타구가 아직 있으면 교체
/// 결과는 타구별로 기억 (되돌리기로 돌아온 같은 타구는 다시 맞추지 않고 바로 교체, 실패·완성한 타구는 다시 하지 않음)
class FlightLandingCompletionRunner {
  FlightLandingCompletionRunner({
    required this.readFlights,
    required this.applyCompletedFlight,
    required this.isEditingByHand,
  });

  // 목록이 바뀐 뒤 맞춤 시작까지 기다림 (점 이어 찍기 중 탭마다 맞추지 않게)
  static const Duration settleDelay = Duration(milliseconds: 400);

  final List<BallFlight> Function() readFlights;
  final void Function(BallFlight before, BallFlight after) applyCompletedFlight;
  // 점 끄는 중 (끝날 때까지 맞춤을 미룸, #371)
  final bool Function() isEditingByHand;

  // 맞춘 타구 > 완성한 타구 (null = 붙일 꼬리 없음 또는 이미 완성한 타구)
  final Map<BallFlight, BallFlight?> _completedFlightByFlight =
      <BallFlight, BallFlight?>{};
  final Set<BallFlight> _runningFlights = <BallFlight>{};
  Timer? _settleTimer;
  bool _isDisposed = false;

  /// 목록 > 기억한 결과는 바로 교체, 새 대상은 기다렸다가(점 끌기 중이면 끝난 뒤) 맞춤
  void requestCompletion(
    List<BallFlight> flights, {
    required double videoAspectRatio,
  }) {
    if (_isDisposed) return;
    bool hasNewTarget = false;
    for (final BallFlight flight in flights) {
      if (!FlightLandingCompletion.isEligible(flight)) continue;
      if (_completedFlightByFlight.containsKey(flight)) {
        final BallFlight? completed = _completedFlightByFlight[flight];
        if (completed != null) {
          scheduleMicrotask(() => _applyIfShown(flight, completed));
        }
        continue;
      }
      hasNewTarget = true;
    }
    if (!hasNewTarget) return;
    _scheduleCompletion(videoAspectRatio);
  }

  void dispose() {
    _isDisposed = true;
    _settleTimer?.cancel();
  }

  void _scheduleCompletion(double videoAspectRatio) {
    _settleTimer?.cancel();
    _settleTimer = Timer(settleDelay, () {
      if (isEditingByHand()) {
        _scheduleCompletion(videoAspectRatio);
        return;
      }
      _completeShownFlights(videoAspectRatio);
    });
  }

  /// 기다린 뒤 지금 목록의 새 대상마다 맞춤 (같은 타구 동시 맞춤 없음)
  void _completeShownFlights(double videoAspectRatio) {
    for (final BallFlight flight in readFlights()) {
      if (!FlightLandingCompletion.isEligible(flight) ||
          _completedFlightByFlight.containsKey(flight) ||
          !_runningFlights.add(flight)) {
        continue;
      }
      unawaited(_completeOne(flight, videoAspectRatio));
    }
  }

  Future<void> _completeOne(BallFlight flight, double videoAspectRatio) async {
    final BallFlight? completed = await FlightLandingCompletion.complete(
      flight,
      videoAspectRatio: videoAspectRatio,
    );
    _runningFlights.remove(flight);
    final bool isChanged = completed != null && completed != flight;
    _completedFlightByFlight[flight] = isChanged ? completed : null;
    if (!isChanged || _isDisposed) return;
    // 완성한 타구는 다시 맞추지 않음 (장면 컷·화면 밖에서 자른 꼬리도 대상 조건에 걸리므로)
    _completedFlightByFlight[completed] = null;
    _applyIfShown(flight, completed);
  }

  void _applyIfShown(BallFlight flight, BallFlight completed) {
    if (_isDisposed || !readFlights().contains(flight)) return;
    applyCompletedFlight(flight, completed);
  }
}
