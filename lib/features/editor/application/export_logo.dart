import 'package:flutter/foundation.dart';

/// 내 로고를 놓는 영상 모서리
enum ExportLogoCorner { topLeft, topRight, bottomLeft, bottomRight }

/// 저장 영상에 넣는 내 로고: 그림 파일, 위치, 켜짐
@immutable
class ExportLogo {
  const ExportLogo({
    this.imagePath,
    this.corner = ExportLogoCorner.topRight,
    this.isOn = false,
  });

  // 앱 안에 복사해 둔 로고 그림 (null: 등록 안 함)
  final String? imagePath;
  final ExportLogoCorner corner;
  final bool isOn;

  /// 저장할 때 넣는가
  bool get isApplied => isOn && imagePath != null;

  ExportLogo copyWith({
    String? imagePath,
    ExportLogoCorner? corner,
    bool? isOn,
  }) => ExportLogo(
    imagePath: imagePath ?? this.imagePath,
    corner: corner ?? this.corner,
    isOn: isOn ?? this.isOn,
  );
}
