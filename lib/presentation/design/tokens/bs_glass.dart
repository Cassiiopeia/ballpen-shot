import 'dart:ui';

/// 유리 토큰 묶음: 채움(위>아래 그라데이션), 테두리, 상단 하이라이트, 블러, 그림자
/// 라이트·다크를 함께 정의, 앱은 다크 고정이라 BsGlassStyle.dark만 사용
class BsGlassStyle {
  const BsGlassStyle({
    required this.fillTopColor,
    required this.fillBottomColor,
    required this.borderColor,
    required this.highlightColor,
    required this.shadowColor,
    required this.blurSigma,
    required this.shadowBlurRadius,
    required this.shadowOffsetY,
  });

  // 채움 위쪽·아래쪽 (불투명도: 위가 조금 더 밝고 아래가 짙음)
  final Color fillTopColor;
  final Color fillBottomColor;
  // 바깥 테두리
  final Color borderColor;
  // 상단 안쪽 반사광 (위쪽 가장자리 얇은 선)
  final Color highlightColor;
  final Color shadowColor;
  // 배경 블러 세기 (sigma)
  final double blurSigma;
  final double shadowBlurRadius;
  final double shadowOffsetY;

  // 어두운 영상·화면 위 유리 (녹색 기운의 검정 + 흰 하이라이트)
  static const BsGlassStyle dark = BsGlassStyle(
    fillTopColor: Color(0x9e1b231d),
    fillBottomColor: Color(0x8c0f1511),
    borderColor: Color(0x2effffff),
    highlightColor: Color(0x38ffffff),
    shadowColor: Color(0x59000000),
    blurSigma: 24,
    shadowBlurRadius: 24,
    shadowOffsetY: 8,
  );

  // 밝은 화면 위 유리 (현재 화면에서는 쓰지 않음, 라이트 테마 도입 시 사용)
  static const BsGlassStyle light = BsGlassStyle(
    fillTopColor: Color(0xb8ffffff),
    fillBottomColor: Color(0x99f2f5f1),
    borderColor: Color(0x33000000),
    highlightColor: Color(0xe6ffffff),
    shadowColor: Color(0x1f000000),
    blurSigma: 24,
    shadowBlurRadius: 20,
    shadowOffsetY: 6,
  );
}
