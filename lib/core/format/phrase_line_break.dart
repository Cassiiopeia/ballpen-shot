import 'japanese_line_break.dart';
import 'korean_line_break.dart';

/// 제목·본문 공통 줄바꿈: 한국어는 어절, 일본어는 문절 중간에서 끊지 않음
abstract final class PhraseLineBreak {
  static String apply(String text) =>
      JapaneseLineBreak.keepPhrasesWhole(KoreanLineBreak.keepWordsWhole(text));
}
