import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('큰 잡음에 밀린 타구음은 재시도 구간에 남음 (#380)', () {
    // 6초 타구음, 2.5초 뒤 훨씬 큰 잡음
    SoundTransient sound(double timeSeconds, double peakRatio) => (
      timeSeconds: timeSeconds,
      clickScore: 0,
      peakRatio: peakRatio,
      highRatio: 0,
      decayMilliseconds: 0,
    );
    final List<SoundTransient> transients = <SoundTransient>[
      sound(6.0, 300),
      sound(8.5, 5000),
    ];
    final List<ImpactWindow> chosen = ImpactWindow.fromSounds(
      transients: transients,
      framesPerSecond: 30,
      totalFrameCount: 360,
    );
    final List<ImpactWindow> suppressed = ImpactWindow.fromSuppressedSounds(
      transients: transients,
      framesPerSecond: 30,
      totalFrameCount: 360,
    );
    expect(chosen.map((ImpactWindow w) => w.impactSeconds), <double>[8.5]);
    expect(suppressed.map((ImpactWindow w) => w.impactSeconds), <double>[6.0]);
  });
}
