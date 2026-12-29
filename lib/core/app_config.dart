/// 빌드 시점 설정 단일 원본 (--dart-define 으로 덮어씀)
abstract final class AppConfig {
  // 의견 보내기 수신 주소 (사용자가 공개 연락처로 지정한 주소, 빈 값이면 메일 대신 복사만 제공)
  // 덮어쓰기: flutter build --dart-define=FEEDBACK_EMAIL=someone@example.com
  static const String feedbackEmail = String.fromEnvironment(
    'FEEDBACK_EMAIL',
    defaultValue: 'chan4760@naver.com',
  );
  // 개인정보처리방침 (web/privacy.html 을 GitHub Pages 로 배포한 주소)
  static const String privacyPolicyUrl =
      'https://cassiiopeia.github.io/ballpen-shot/privacy.html';

  // App Store 앱 번호, Play 패키지 이름 (android/app/build.gradle.kts applicationId)
  static const String appStorePageUrl =
      'https://apps.apple.com/app/id6841714689';
  static const String playStorePageUrl =
      'https://play.google.com/store/apps/details?id=kr.suhsaechan.ballpen_shot';

  /// 후기를 쓰는 스토어 페이지 (iOS 는 작성 화면, Play 는 앱 페이지)
  static Uri toStoreReviewUri({required bool isApple}) => Uri.parse(
    isApple ? '$appStorePageUrl?action=write-review' : playStorePageUrl,
  );

  /// 처리방침 주소 + 앱 언어 (?lang=ko|en|ja, 페이지에 없는 언어는 영어)
  static Uri toPrivacyPolicyUri(String languageCode) => Uri.parse(
    privacyPolicyUrl,
  ).replace(queryParameters: <String, String>{'lang': languageCode});
}
