import '../domain/impact_sound_finder.dart';

/// 스윙 영상 오디오 읽기 계약: 모노 표본 (무음이거나 읽지 못하면 null)
abstract class SwingAudioSource {
  Future<AudioSamples?> readAudioSamples();
}
