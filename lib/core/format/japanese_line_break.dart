/// 일본어 문절 단위 줄바꿈: 문절 안 글자를 너비 없는 이음표(U+200D)로 이어 문절 사이에서만 줄이 바뀜
/// 띄어쓰기가 없어 Flutter 는 "削 / 除"처럼 낱말 중간에서 끊음
/// 문절 경계(근사) 2가지: 조사 を 뒤, 히라가나·읽점 뒤에서 한자·가타카나·숫자·영문이 시작하는 곳
abstract final class JapaneseLineBreak {
  static const String _zeroWidthJoiner = '\u200D';

  // 가나가 든 글만 일본어로 봄 (다른 언어는 그대로)
  static final RegExp _kana = RegExp(r'[\u3041-\u30FF]');
  static final RegExp _hiragana = RegExp(r'[\u3041-\u309F]');
  // 문절 첫 글자가 될 수 있는 것: 가타카나, 한자, 숫자, 영문
  static final RegExp _phraseStart = RegExp(
    r'[\u30A1-\u30FA\u3400-\u9FFF0-9A-Za-z０-９]',
  );
  // 뒤 낱말에 붙는 존대 접두어 (ご利用)
  static const Set<String> _honorificPrefixes = <String>{'お', 'ご'};

  static String keepPhrasesWhole(String text) {
    if (!_kana.hasMatch(text)) return text;
    final List<String> characters = text.runes
        .map(String.fromCharCode)
        .toList();
    final StringBuffer joined = StringBuffer();
    for (int index = 0; index < characters.length; index++) {
      if (index > 0 &&
          !_isPhraseBoundary(characters[index - 1], characters[index])) {
        joined.write(_zeroWidthJoiner);
      }
      joined.write(characters[index]);
    }
    return joined.toString();
  }

  static bool _isPhraseBoundary(String previous, String next) {
    if (previous == ' ' || previous == '\n' || next == ' ' || next == '\n') {
      return true;
    }
    final bool isAfterParticle =
        previous == 'を' &&
        (_phraseStart.hasMatch(next) || _hiragana.hasMatch(next));
    final bool isAfterKanaRun =
        (previous == '、' ||
            _hiragana.hasMatch(previous) &&
                !_honorificPrefixes.contains(previous)) &&
        _phraseStart.hasMatch(next);
    return isAfterParticle || isAfterKanaRun;
  }
}
