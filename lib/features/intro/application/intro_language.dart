import 'dart:ui';

/// 첫 실행 글의 언어: 휴대폰 언어 > 한국어, 일본어, 그 밖은 영어
enum IntroLanguage {
  korean,
  japanese,
  english;

  static IntroLanguage of(Locale locale) => switch (locale.languageCode) {
    'ko' => IntroLanguage.korean,
    'ja' => IntroLanguage.japanese,
    _ => IntroLanguage.english,
  };
}
