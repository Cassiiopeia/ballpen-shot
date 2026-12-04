import 'dart:typed_data';

import 'ball_model_settings.dart';

/// 변화 감지 게이트 (#166): 직전에 추론한 입력과 거의 같은 입력(정지 장면, 지면 보정 뒤 같은 크롭)이면 직전 히트맵 재사용
/// 같음 = 값 차(0..1)가 changeGateValueThreshold 를 넘는 값 수가 changeGateMaximumChangedValues 이하
/// 공 움직임·흔들림·줌은 많은 값이 바뀌어 다시 추론 (원래 방식 복귀), 허용 안 된 위치(타구음 창)는 항상 추론
class ModelInputChangeGate {
  Float32List? _lastInput;
  Float32List? _lastOutput;
  int inferredCount = 0;
  int reusedCount = 0;

  /// 입력 > 히트맵 (허용 위치이고 직전 입력과 거의 같으면 직전 결과, 아니면 추론 후 기억)
  Future<Float32List> infer(
    Float32List input, {
    required bool isReuseAllowed,
    required Future<Float32List> Function() predict,
  }) async {
    final Float32List? lastInput = _lastInput, lastOutput = _lastOutput;
    if (isReuseAllowed &&
        lastInput != null &&
        lastOutput != null &&
        isNearlySame(lastInput, input)) {
      reusedCount++;
      return lastOutput;
    }
    final Float32List output = await predict();
    inferredCount++;
    _lastInput = input;
    _lastOutput = output;
    return output;
  }

  /// 게이트 허용 프레임: 켜져 있고 모든 타구음 후보 창(후보 -1.5s ~ +1.0s) 밖
  static bool isReuseAllowedFrame(
    int frame,
    List<double> soundSeconds,
    double framesPerSecond,
  ) {
    if (!BallModelSettings.isChangeGateEnabled) return false;
    for (final double seconds in soundSeconds) {
      final int center = (seconds * framesPerSecond).round();
      if (frame >=
              center -
                  (BallModelSettings.windowBeforeSeconds * framesPerSecond)
                      .round() &&
          frame <=
              center +
                  (BallModelSettings.windowAfterSeconds * framesPerSecond)
                      .round()) {
        return false;
      }
    }
    return true;
  }

  /// 두 입력이 거의 같은지 (모양이 다르면 다름)
  static bool isNearlySame(Float32List first, Float32List second) {
    if (first.length != second.length) return false;
    int changedValues = 0;
    for (int index = 0; index < first.length; index++) {
      final double difference = first[index] - second[index];
      if (difference > BallModelSettings.changeGateValueThreshold ||
          difference < -BallModelSettings.changeGateValueThreshold) {
        if (++changedValues >
            BallModelSettings.changeGateMaximumChangedValues) {
          return false;
        }
      }
    }
    return true;
  }
}
