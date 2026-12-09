import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 타구 구간 반복 미리보기: 임팩트 0.3초 전 > 착지(마지막 점)까지 재생, 끝나면 처음으로 (#245)
/// 켜는 쪽(프리셋·효과 시트)이 start·stop 호출, 직접 재생을 멈추면 반복도 끝
class EditorFlightLoopPreview {
  EditorFlightLoopPreview({required this.playback});

  final EditorPlayback playback;

  // 구간 반복을 켜는 탭 (고른 효과가 움직이며 어떻게 보이는지 확인)
  static const Set<EditorTab> loopTabs = <EditorTab>{
    EditorTab.preset,
    EditorTab.effect,
  };

  /// 시트가 구간 반복 탭으로 열려 있는지 (이 동안의 재생은 사용자 재생이 아님)
  static bool isLoopTabOpen(EditorState state) =>
      state.isOptionSheetOpen && loopTabs.contains(state.selectedTab);

  // 임팩트보다 먼저 시작하는 여유 (공이 떠나는 순간이 보이게)
  static const Duration leadInDuration = Duration(milliseconds: 300);

  Duration? _loopStart;
  Duration? _loopEnd;

  bool get isLooping => _loopStart != null;

  /// 타구 > 반복 구간 (임팩트 시각·점 2개 이상 없으면 null)
  static (Duration, Duration)? toLoopRange(BallFlight flight) {
    final Duration? impactTime = flight.markerTime;
    if (impactTime == null || flight.points.length < 2) return null;
    final Duration loopEnd = flight.points.last.time;
    if (loopEnd <= impactTime) return null;
    final Duration loopStart = impactTime - leadInDuration;
    return (loopStart < Duration.zero ? Duration.zero : loopStart, loopEnd);
  }

  /// 반복 시작 (같은 구간이 이미 돌고 있으면 그대로)
  Future<void> start(BallFlight flight) async {
    final (Duration, Duration)? loopRange = toLoopRange(flight);
    if (loopRange == null) {
      await stop();
      return;
    }
    final (Duration loopStart, Duration loopEnd) = loopRange;
    if (loopStart == _loopStart && loopEnd == _loopEnd) return;
    if (!isLooping) {
      playback.position.addListener(_onPositionChanged);
      playback.isPlaying.addListener(_onPlayingChanged);
    }
    _loopStart = loopStart;
    _loopEnd = loopEnd;
    await playback.seekTo(loopStart);
    if (!playback.isPlaying.value) await playback.togglePlayback();
  }

  /// 반복 끝: 재생 중이면 멈춤
  Future<void> stop() async {
    if (!isLooping) return;
    _detach();
    if (playback.isPlaying.value) await playback.togglePlayback();
  }

  void dispose() => _detach();

  void _detach() {
    playback.position.removeListener(_onPositionChanged);
    playback.isPlaying.removeListener(_onPlayingChanged);
    _loopStart = null;
    _loopEnd = null;
  }

  /// 착지를 지나면 처음으로
  void _onPositionChanged() {
    final Duration? loopStart = _loopStart;
    final Duration? loopEnd = _loopEnd;
    if (loopStart == null || loopEnd == null) return;
    if (playback.position.value >= loopEnd) playback.seekTo(loopStart);
  }

  /// 사용자가 재생을 멈추면 반복 끝 (영상 끝에서 멈춘 경우는 처음으로 돌려 계속)
  void _onPlayingChanged() {
    if (playback.isPlaying.value) return;
    final Duration? loopStart = _loopStart;
    final Duration? loopEnd = _loopEnd;
    if (loopStart != null &&
        loopEnd != null &&
        playback.position.value >= loopEnd) {
      playback.seekTo(loopStart).then((_) => playback.togglePlayback());
      return;
    }
    _detach();
  }
}
