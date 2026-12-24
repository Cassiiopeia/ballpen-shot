import 'dart:ui';

/// 소개 첫 쪽 글: 휴대폰 언어 > 한국어, 일본어, 그 밖은 영어
/// 소개 영상에는 글자를 넣지 않아 언어마다 영상을 따로 만들지 않음
enum IntroTexts {
  korean(
    title: '공이 날아간 선을 그려요',
    line: '스윙 영상만 고르면 돼요',
    next: '다음',
    skip: '건너뛰기',
    filmDescription: '골프 스윙 뒤로 공이 날아간 붉은 선이 그려지는 영상',
  ),
  japanese(
    title: 'ボールの軌道を描きます',
    line: 'スイング動画を選ぶだけ',
    next: '次へ',
    skip: 'スキップ',
    filmDescription: 'ゴルフスイングのあと、ボールの軌道が赤い線で描かれる動画',
  ),
  english(
    title: 'See your ball flight',
    line: 'Just pick a swing video',
    next: 'Next',
    skip: 'Skip',
    filmDescription:
        'Video of golf swings with the ball flight drawn as a red line',
  );

  const IntroTexts({
    required this.title,
    required this.line,
    required this.next,
    required this.skip,
    required this.filmDescription,
  });

  factory IntroTexts.of(Locale locale) => switch (locale.languageCode) {
    'ko' => IntroTexts.korean,
    'ja' => IntroTexts.japanese,
    _ => IntroTexts.english,
  };

  final String title;
  final String line;
  final String next;
  final String skip;
  final String filmDescription;
}
