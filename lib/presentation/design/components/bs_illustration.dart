import 'package:flutter/widgets.dart';

/// 앱 그림 종류 > 자산 경로 (원본: 이미지 하네스의 3D 마스코트 WebP 와 tool/ 렌더. 캐릭터는 투명 배경 512px, 장면은 1024x576)
enum BsIllustrationKind {
  // 시작 화면: 궤적을 타고 날아가는 공
  homeFlight('assets/illustrations/ball_flight.webp'),
  // 즐겨찾기 빈 상태
  favoritesEmpty('assets/illustrations/ball_star.webp'),
  // 분석 목록 시트 머리
  analysisSearching('assets/illustrations/ball_search.webp'),
  // 작업 완료·실패 (영상 저장, 분석 목록)
  taskSucceeded('assets/illustrations/ball_success.webp'),
  taskFailed('assets/illustrations/ball_sad.webp'),
  // 권한 시트: 사진 저장, 분석 완료 알림 (#152)
  photoSavePermission('assets/illustrations/ball_photo.webp'),
  analysisNotificationPermission('assets/illustrations/ball_bell.webp'),
  // 설정의 궤적 선 미리보기 장면: 왼쪽 아래 골퍼 공, 오른쪽 깃발, 빈 밤하늘
  trajectoryPreviewScene('assets/illustrations/ball_course.webp'),
  // 코스 스윙 장면의 세 층: 클럽 지운 배경, 클럽, 장갑 (brand/generate_course_swing_layers.py 생성)
  courseSwingBackground('assets/illustrations/ball_course_background.webp'),
  courseSwingClub('assets/illustrations/ball_course_club.webp'),
  courseSwingGloves('assets/illustrations/ball_course_gloves.webp'),
  // 첫 실행 티샷 영상의 첫 장면과 마지막 장면 (tool/intro_drive_scene.py 렌더)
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
  });

  /// 장면 그림: 주어진 자리를 가득 채움
  const BsIllustration.fill({super.key, required this.kind}) : size = null;

  final BsIllustrationKind kind;
  final double? size;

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
      ),
    );
  }
}
