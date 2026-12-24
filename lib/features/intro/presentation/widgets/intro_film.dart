import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 소개 영상: 실제 스윙 3개(사람은 흰 실루엣) + 앱이 분석해 그린 선, 한 번 재생하고 마지막 장면에 멈춤
/// 동작 줄이기면 마지막 장면만, 재생할 수 없으면 검은 배경만 (글과 버튼은 그대로 쓸 수 있음)
class IntroFilm extends StatefulWidget {
  const IntroFilm({super.key, required this.description});

  // 화면을 읽어 주는 기능용 설명
  final String description;

  @override
  State<IntroFilm> createState() => _IntroFilmState();
}

class _IntroFilmState extends State<IntroFilm> {
  static const String _assetPath = 'assets/videos/intro_film.mp4';
  // 장면이 낮아져도 선의 꼭대기와 치는 사람이 함께 보이는 세로 위치 (-1 위 ~ 1 아래)
  static const double _verticalFocus = -0.15;
  // 아래쪽이 배경으로 스며들기 시작하는 높이 비율
  static const double _fadeStart = 0.82;

  final VideoPlayerController _controller = VideoPlayerController.asset(
    _assetPath,
    // 듣고 있던 음악을 끊지 않음
    videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
  );
  bool _hasStarted = false;
  bool _isReady = false;
  bool _isMotionReduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool wasMotionReduced = _isMotionReduced;
    _isMotionReduced = BsMotion.isReduced(context);
    if (!_hasStarted) {
      _hasStarted = true;
      unawaited(_start());
    } else if (_isMotionReduced && !wasMotionReduced && _isReady) {
      // 재생 중에 동작 줄이기가 전달되면 마지막 장면으로 (#751)
      unawaited(_showLastFrame());
    }
  }

  Future<void> _showLastFrame() async {
    await _controller.pause();
    await _controller.seekTo(_controller.value.duration);
  }

  Future<void> _start() async {
    try {
      await _controller.initialize();
      // 설치 직후 첫 화면은 그리기 준비로 멈출 수 있어(#697) 화면에 실제로 나온 뒤 재생
      await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
      if (!mounted) return;
      await _controller.setVolume(0);
      if (_isMotionReduced) {
        await _showLastFrame();
      } else {
        await _controller.play();
      }
      if (mounted) setState(() => _isReady = true);
    } on Exception catch (error) {
      AppLogger.warning('intro film', 'cannot play', error: error);
    }
  }

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.description,
      image: true,
      child: AnimatedOpacity(
        opacity: _isReady ? 1 : 0,
        duration: BsMotion.resolve(context, BsMotion.fadeIn),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (_isReady)
              ClipRect(
                child: FittedBox(
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, _verticalFocus),
                  child: SizedBox.fromSize(
                    size: _controller.value.size,
                    child: VideoPlayer(_controller),
                  ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: <double>[_fadeStart, 1],
                  colors: <Color>[BsColors.transparent, BsColors.background],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
