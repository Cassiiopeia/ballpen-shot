import 'package:flutter/widgets.dart';

/// 첫 실행 소개 영상의 마지막 장면 그림: 동작 줄이기에서 영상 대신 표시 (#751)
/// 영상 끝으로 건너뛰면 첫 장면이 2초 넘게 남아 그림을 씀
class BsIntroStillImage extends StatelessWidget {
  const BsIntroStillImage({super.key, required this.alignment});

  // 영상을 바꾸면 다시 생성: ffmpeg -sseof -0.2 -i intro_film.mp4 -update 1 -q:v 4 intro_film_last_frame.jpg
  static const String _assetPath = 'assets/videos/intro_film_last_frame.jpg';

  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      _assetPath,
      fit: BoxFit.cover,
      alignment: alignment,
      excludeFromSemantics: true,
    );
  }
}
