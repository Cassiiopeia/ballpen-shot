/// 붙여 넣은 글 > 코드 (등록 링크는 code= 값만, 그 밖의 링크는 빈 값, 영문·숫자 외 글자 제거)
/// 코드 값은 로그·저장에 남기지 않음
String toPromoCodeText(String input) {
  final String? linkCode = _linkCodePattern.firstMatch(input)?.group(1);
  if (linkCode == null && input.contains('://')) return '';
  final String code = (linkCode ?? input)
      .replaceAll(_disallowedCharacters, '')
      .toUpperCase();
  return code.length > promoCodeMaximumLength
      ? code.substring(0, promoCodeMaximumLength)
      : code;
}

// 입력 상한 (Play 일회용 코드보다 넉넉하게)
const int promoCodeMaximumLength = 40;

final RegExp _linkCodePattern = RegExp(r'[?&]code=([A-Za-z0-9]+)');
final RegExp _disallowedCharacters = RegExp(r'[^A-Za-z0-9]');
