/// 단어 단위 줄바꿈: 띄어쓰기 사이 글자를 너비 없는 이음표(U+200D)로 이어 띄어쓰기에서만 줄이 바뀜
/// Flutter 줄바꿈은 한글 음절마다 끊을 수 있어 "그 / 려져요"처럼 단어 중간에서 갈림 (#393)
abstract final class KoreanLineBreak {
  static const String _zeroWidthJoiner = '\u200D';

  static String keepWordsWhole(String text) => text
      .split(' ')
      .map(
        (String word) =>
            word.runes.map(String.fromCharCode).join(_zeroWidthJoiner),
      )
      .join(' ');
}
