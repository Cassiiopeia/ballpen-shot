import 'package:flutter/widgets.dart';

/// 앱 그림 종류 > 자산 경로 (원본: 이미지 하네스로 만든 투명 배경 PNG)
/// photoSavePermission: 사진 저장 권한 시트, analysisNotificationPermission: 분석 완료 알림 권한 시트 (#152)
enum BsIllustrationKind {
  photoSavePermission('assets/illustrations/photo_save_permission.png'),
  analysisNotificationPermission(
    'assets/illustrations/analysis_notification_permission.png',
  );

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
