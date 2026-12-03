import 'dart:ui';

/// 궤적 프리셋 펜 색상 팔레트: 프리셋이 쓰는 색 18개의 단일 원본 (ARGB)
/// 색 리터럴 Color(0x 는 이 파일에서만 허용 (규칙 테스트)
abstract final class PenColorPalette {
  // 투어: 중계 영상 트레이서 주황빨강, 클린: 흰 선
  static const Color tourOrangeRed = Color(0xFFF03C23);
  static const Color cleanWhite = Color(0xFFFAFAFA);
  static const Color ballpenBlue = Color(0xFF2F6BFF);
  static const Color highlighterYellow = Color(0xFFFFE600);
  static const Color neonMint = Color(0xFF3DFFB4);
  static const Color neonSky = Color(0xFF38C6FF);
  static const Color chalkWhite = Color(0xFFF7F5EE);
  static const Color cometYellow = Color(0xFFFFD84A);
  static const Color broadcastRed = Color(0xFFFF2D2D);
  static const Color sunsetOrange = Color(0xFFFF8A1F);
  static const Color sunsetPink = Color(0xFFFF4F9A);
  static const Color thinLineWhite = Color(0xFFFFFFFF);
  static const Color tracerRed = Color(0xFFFF3B4E);
  static const Color meteorViolet = Color(0xFF7B5CFF);
  static const Color meteorCyan = Color(0xFF3FD0FF);
  // 중계 2색: 상승 파랑(불투명도 0.9 포함), 정점 부근 빨강
  static const Color broadcastDuoBlue = Color(0xE62F6BFF);
  static const Color broadcastDuoRed = Color(0xFFFF3B30);
  static const Color laserMagenta = Color(0xFFFF2BD6);
}
