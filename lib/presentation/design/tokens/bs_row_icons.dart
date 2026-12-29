import 'package:flutter/material.dart';

/// 설정 줄 앞 아이콘: 뜻 하나에 아이콘 하나 (선 아이콘)
abstract final class BsRowIcons {
  // PRO, 저장 공간
  static const IconData cleanup = Icons.cleaning_services_outlined;
  static const IconData recentlyDeleted = Icons.delete_outline_rounded;
  // 궤적 선
  static const IconData lineStyle = Icons.brush_outlined;
  static const IconData fadeOut = Icons.opacity_rounded;
  // 분석
  static const IconData autoTrim = Icons.content_cut_rounded;
  static const IconData deviceTuning = Icons.speed_rounded;
  static const IconData customAnalysis = Icons.tune_rounded;
  // 표시
  static const IconData mirror = Icons.flip_rounded;
  static const IconData distanceUnit = Icons.straighten_rounded;
  // 영상 저장
  static const IconData resolution = Icons.high_quality_outlined;
  static const IconData trajectory = Icons.gesture_rounded;
  static const IconData playbackSpeed = Icons.slow_motion_video_rounded;
  // 권한
  static const IconData photoSave = Icons.photo_library_outlined;
  static const IconData notification = Icons.notifications_none_rounded;
  // 광고
  static const IconData rewardedAd = Icons.play_circle_outline_rounded;
  static const IconData adPrivacy = Icons.privacy_tip_outlined;
  // 정보
  static const IconData intro = Icons.slideshow_rounded;
  static const IconData editorGuide = Icons.help_outline_rounded;
  static const IconData feedback = Icons.mail_outline_rounded;
  static const IconData rateApp = Icons.star_outline_rounded;
  static const IconData privacyPolicy = Icons.shield_outlined;
  static const IconData licenses = Icons.description_outlined;
  static const IconData appVersion = Icons.info_outline_rounded;
  // 의견 보내기
  static const IconData diagnostics = Icons.monitor_heart_outlined;
  static const IconData diagnosticsPreview = Icons.visibility_outlined;
}
