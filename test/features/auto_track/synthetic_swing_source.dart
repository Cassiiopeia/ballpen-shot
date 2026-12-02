import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';

/// 합성 스윙 장면 설정 (Python 프로토타입의 합성 영상과 같은 규칙을 회색 프레임으로 단순화)
/// 하늘+잔디 배경과 노이즈, 정지한 흰 공, 임팩트 뒤 원근으로 줄어들며 멀어지는 공,
/// 연습 스윙 때 공 옆에서 느리게 흩어지는 디봇 조각(어두운 것 + 밝은 것), 클릭음·둔탁음
class SyntheticSwingScene {
  const SyntheticSwingScene({
    this.framesPerSecond = 60,
    this.durationSeconds = 3.5,
    this.impactTimes = const <double>[],
    this.practiceTimes = const <double>[],
    this.nudgeTime,
    this.hasBall = true,
    this.hasAudio = true,
    this.minimumFlyingRadius = 0,
  });

  final double framesPerSecond;
  final double durationSeconds;
  // 실제 타구 시각들 (타구 사이에는 새 공이 같은 자리에 놓임)
  final List<double> impactTimes;
  // 공 옆에서 디봇만 날리는 연습 스윙 시각들
  final List<double> practiceTimes;
  // 공을 천천히 옆으로 밀어내는 시각 (타구 아님)
  final double? nudgeTime;
  final bool hasBall;
  final bool hasAudio;
  // 0보다 크면 날아가는 공이 이 반지름 밑으로 작아지지 않음 (발사 창 뒤에도 보이는 하늘의 공)
  final double minimumFlyingRadius;

  /// 임팩트가 처음 반영되는 프레임 번호
  int impactFrame(double impactTime) => (impactTime * framesPerSecond).ceil();
}

/// 합성 장면을 프레임·오디오 소스로 제공 (요청한 프레임만 그때그때 그림)
class SyntheticSwingSource implements SwingFrameSource, SwingAudioSource {
  SyntheticSwingSource(this.scene);

  static const int frameWidth = 180;
  static const int frameHeight = 320;
  static const int audioSampleRate = 22050;
  // 공: 정지 위치, 반지름(픽셀), 화면 초기 속도(픽셀/초), 깊이 방향 멀어지는 비율(1/초)
  static const double ballX = 96;
  static const double ballY = 250;
  static const double ballRadius = 3.2;
  static const double ballScreenSpeed = 2600;
  static const double ballDepthRate = 14;
  // 새 공이 다시 놓이기까지 걸리는 시간 (초)
  static const double ballReturnSeconds = 0.8;
  // 밝기: 하늘, 잔디, 공, 밝은 조각, 어두운 조각
  static const int skyBrightness = 205;
  static const int grassBrightness = 92;
  static const int ballBrightness = 246;
  static const int lightFragmentBrightness = 170;
  static const int darkFragmentBrightness = 45;
  static const int horizonRow = 140;

  final SyntheticSwingScene scene;
  int readFrameCount = 0;
  // 0보다 크면 그 번호의 읽기 호출에서 예외 (실패 처리 시험용)
  int failingReadCall = 0;
  int _readCallCount = 0;

  @override
  Future<SwingVideoInfo> readVideoInfo() async => SwingVideoInfo(
    framesPerSecond: scene.framesPerSecond,
    durationSeconds: scene.durationSeconds,
    analysisWidth: frameWidth,
    analysisHeight: frameHeight,
  );

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async {
    _readCallCount++;
    if (_readCallCount == failingReadCall) throw StateError('read failed');
    readFrameCount += frameIndices.length;
    return <GrayFrame>[
      for (final int frameIndex in frameIndices)
        GrayFrame(
          width: frameWidth,
          height: frameHeight,
          pixels: renderFrame(frameIndex),
          timeSeconds: frameIndex / scene.framesPerSecond,
        ),
    ];
  }

  /// 프레임 하나: 배경 > 공 > 디봇 조각 > 노이즈
  Uint8List renderFrame(int frameIndex) {
    final double time = frameIndex / scene.framesPerSecond;
    final Uint8List pixels = Uint8List(frameWidth * frameHeight);
    for (int row = 0; row < frameHeight; row++) {
      final int base = row < horizonRow ? skyBrightness : grassBrightness;
      pixels.fillRange(row * frameWidth, (row + 1) * frameWidth, base);
    }
    final ({double x, double y, double radius})? ball = _ballAt(time);
    if (ball != null) {
      _drawDisk(pixels, ball.x, ball.y, ball.radius, ballBrightness);
    }
    for (final double practiceTime in scene.practiceTimes) {
      _drawFragments(pixels, time - practiceTime);
    }
    // 프레임마다 다른 약한 노이즈 (-3..3)
    final math.Random random = math.Random(frameIndex * 7919 + 17);
    for (int pixelIndex = 0; pixelIndex < pixels.length; pixelIndex++) {
      pixels[pixelIndex] = (pixels[pixelIndex] + random.nextInt(7) - 3).clamp(
        0,
        255,
      );
    }
    return pixels;
  }

  /// 시각 > 공 위치와 반지름 (화면에 없으면 null)
  ({double x, double y, double radius})? _ballAt(double time) {
    if (!scene.hasBall) return null;
    final double? nudgeTime = scene.nudgeTime;
    if (nudgeTime != null && time > nudgeTime) {
      // 1초에 걸쳐 느려지며 오른쪽으로 40픽셀 굴러감
      final double elapsed = math.min(time - nudgeTime, 1);
      return (
        x: ballX + 80 * (elapsed - elapsed * elapsed / 2),
        y: ballY,
        radius: ballRadius,
      );
    }
    double? lastImpactTime;
    for (final double impactTime in scene.impactTimes) {
      if (time > impactTime) lastImpactTime = impactTime;
    }
    if (lastImpactTime == null) return (x: ballX, y: ballY, radius: ballRadius);
    final double elapsed = time - lastImpactTime;
    final bool hasNextShot = scene.impactTimes.any(
      (double impactTime) => impactTime > lastImpactTime!,
    );
    if (hasNextShot && elapsed > ballReturnSeconds) {
      return (x: ballX, y: ballY, radius: ballRadius);
    }
    // 원근 운동: 거리 = 속도 * 시간 / (1 + 비율 * 시간), 크기도 같은 비율로 줄어듦 (하한 minimumFlyingRadius)
    final double shrink = 1 + ballDepthRate * elapsed;
    final double radius = math.max(
      ballRadius / shrink,
      scene.minimumFlyingRadius,
    );
    if (radius < 0.45) return null;
    return (
      x: ballX + 0.06 * ballScreenSpeed * elapsed / shrink,
      y: ballY - ballScreenSpeed * elapsed / shrink,
      radius: radius,
    );
  }

  /// 디봇 조각 8개: 공 왼쪽 30픽셀 지점에서 위쪽 부채꼴로 느리게 튀었다 떨어짐 (앞 2개는 밝음)
  void _drawFragments(Uint8List pixels, double elapsed) {
    if (elapsed <= 0 || elapsed > 0.6) return;
    for (int fragmentIndex = 0; fragmentIndex < 8; fragmentIndex++) {
      final double direction = (-50 + fragmentIndex * 14) * math.pi / 180;
      final double speed = 90 + fragmentIndex * 25;
      final double x = ballX - 30 + speed * math.sin(direction) * elapsed;
      final double y =
          ballY +
          4 -
          speed * math.cos(direction) * elapsed +
          0.5 * 900 * elapsed * elapsed;
      if (y > ballY + 4) continue;
      _drawDisk(
        pixels,
        x,
        y,
        1.6,
        fragmentIndex < 2 ? lightFragmentBrightness : darkFragmentBrightness,
      );
    }
  }

  /// 원 그리기 (화소를 3x3으로 나눠 덮인 비율만큼 섞음)
  void _drawDisk(
    Uint8List pixels,
    double centerX,
    double centerY,
    double radius,
    int brightness,
  ) {
    final int reach = radius.ceil() + 1;
    for (
      int row = centerY.floor() - reach;
      row <= centerY.floor() + reach;
      row++
    ) {
      if (row < 0 || row >= frameHeight) continue;
      for (
        int column = centerX.floor() - reach;
        column <= centerX.floor() + reach;
        column++
      ) {
        if (column < 0 || column >= frameWidth) continue;
        int coveredCount = 0;
        for (int subRow = 0; subRow < 3; subRow++) {
          for (int subColumn = 0; subColumn < 3; subColumn++) {
            final double offsetX = column + (subColumn + 0.5) / 3 - centerX;
            final double offsetY = row + (subRow + 0.5) / 3 - centerY;
            if (offsetX * offsetX + offsetY * offsetY <= radius * radius) {
              coveredCount++;
            }
          }
        }
        if (coveredCount == 0) continue;
        final int pixelIndex = row * frameWidth + column;
        pixels[pixelIndex] =
            (pixels[pixelIndex] * (9 - coveredCount) +
                brightness * coveredCount) ~/
            9;
      }
    }
  }

  /// 오디오: 약한 배경 + 타구마다 짧은 클릭음 + 연습 스윙·밀기마다 둔탁음
  @override
  Future<AudioSamples?> readAudioSamples() async {
    if (!scene.hasAudio) return null;
    final math.Random random = math.Random(99);
    final Float32List samples = Float32List(
      (scene.durationSeconds * audioSampleRate).round(),
    );
    double smoothed = 0;
    for (int sampleIndex = 0; sampleIndex < samples.length; sampleIndex++) {
      smoothed = 0.97 * smoothed + 0.03 * (random.nextDouble() * 2 - 1);
      samples[sampleIndex] = 0.05 * smoothed;
    }
    void addBurst(double startTime, double decaySeconds, bool isSharp) {
      final int start = (startTime * audioSampleRate).round();
      double lowPassed = 0;
      for (int offset = 0; offset < audioSampleRate ~/ 5; offset++) {
        final int sampleIndex = start + offset;
        if (sampleIndex >= samples.length) break;
        final double noise = random.nextDouble() * 2 - 1;
        lowPassed = 0.95 * lowPassed + 0.05 * noise;
        final double envelope = math.exp(
          -offset / audioSampleRate / decaySeconds,
        );
        samples[sampleIndex] +=
            envelope * (isSharp ? 0.7 * noise : 2.5 * lowPassed);
      }
    }

    for (final double impactTime in scene.impactTimes) {
      addBurst(impactTime + 0.01, 0.004, true);
    }
    for (final double practiceTime in scene.practiceTimes) {
      addBurst(practiceTime + 0.01, 0.03, false);
    }
    return AudioSamples(samples: samples, sampleRate: audioSampleRate);
  }
}
