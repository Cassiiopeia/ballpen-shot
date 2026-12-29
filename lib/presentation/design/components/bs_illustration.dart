import 'package:flutter/widgets.dart';

/// 앱 그림 종류 > 자산 경로 (원본: tool/ 렌더)
enum BsIllustrationKind {
  // 첫 실행 티샷 영상의 첫 장면과 마지막 장면 (tool/intro_drive_scene.py 렌더), 마지막 장면은 설정의 선 미리보기 배경
  introDriveFirst('assets/illustrations/intro_drive_first.webp'),
  introDriveLast('assets/illustrations/intro_drive_last.webp'),
  // 새 버전 안내 영상의 첫·마지막 장면 (tool/update_ball_scene.py 렌더)
  updateBallFirst('assets/illustrations/update_ball_first.webp'),
  updateBallLast('assets/illustrations/update_ball_last.webp'),
  // PRO 장면의 공: 옆빛, 원 밖 투명 (tool/pro_ball_still.py 렌더)
  proBall('assets/illustrations/pro_ball.webp');

  // 첫 실행 티샷 영상
  static const String introDriveVideoPath =
      'assets/illustrations/intro_drive.mp4';
  // 새 버전 안내 영상: 소리 트랙 없음, 검정 바탕 3:4
  static const String updateBallVideoPath =
      'assets/illustrations/update_ball.mp4';

  const BsIllustrationKind(this.assetPath);

  final String assetPath;
}

/// 앱 그림: 화면 코드는 경로 대신 종류로 그림을 고름 (장식용, 읽기 도구는 건너뜀)
class BsIllustration extends StatelessWidget {
  const BsIllustration({
    super.key,
    required this.kind,
    required double this.size,
  }) : alignment = Alignment.center;

  /// 장면 그림: 주어진 자리를 가득 채움, alignment 는 잘릴 때 남길 곳
  const BsIllustration.fill({
    super.key,
    required this.kind,
    this.alignment = Alignment.center,
  }) : size = null;

  final BsIllustrationKind kind;
  final double? size;
  final Alignment alignment;

  /// 움직임을 시작하기 전에 그림을 미리 읽음 (첫 장면이 비거나 끊기지 않게)
  static Future<void> precache(
    BuildContext context,
    List<BsIllustrationKind> kinds,
  ) => Future.wait(<Future<void>>[
    for (final BsIllustrationKind kind in kinds)
      precacheImage(AssetImage(kind.assetPath), context),
  ]);

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Image.asset(
        kind.assetPath,
        width: size,
        height: size,
        fit: size == null ? BoxFit.cover : BoxFit.contain,
        alignment: alignment,
      ),
    );
  }
}
