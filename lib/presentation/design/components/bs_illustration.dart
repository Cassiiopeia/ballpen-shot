import 'package:flutter/widgets.dart';

/// 앱 그림 종류 > 자산 경로 (원본: 이미지 하네스의 3D 마스코트, 투명 배경 512px WebP)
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
  analysisNotificationPermission('assets/illustrations/ball_bell.webp');

  const BsIllustrationKind(this.assetPath);

  final String assetPath;
}

/// 앱 그림: 화면 코드는 경로 대신 종류로 그림을 고름 (장식용, 읽기 도구는 건너뜀)
class BsIllustration extends StatelessWidget {
  const BsIllustration({super.key, required this.kind, required this.size});

  final BsIllustrationKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Image.asset(
        kind.assetPath,
        width: size,
        height: size,
        fit: BoxFit.contain,
      ),
    );
  }
}
