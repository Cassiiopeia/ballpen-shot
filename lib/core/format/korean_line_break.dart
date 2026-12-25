/// 단어 단위 줄바꿈: 띄어쓰기 사이 글자를 너비 없는 이음표(U+200D)로 이어 띄어쓰기에서만 줄이 바뀜
/// Flutter 줄바꿈은 한글 음절마다 끊을 수 있어 "그 / 려져요"처럼 단어 중간에서 갈림 (#393)
abstract final class KoreanLineBreak {
  static const String _zeroWidthJoiner = '\u200D';

  // 한글 음절 (이 글자가 든 낱말만 이음, 일본어·영어는 원래 줄바꿈 유지)
  static final RegExp _hangul = RegExp(r'[\uAC00-\uD7A3]');

  static String keepWordsWhole(String text) => text
      .split(' ')
      .map(
        (String word) => _hangul.hasMatch(word)
            ? word.runes.map(String.fromCharCode).join(_zeroWidthJoiner)
            : word,
      )
      .join(' ');
}
