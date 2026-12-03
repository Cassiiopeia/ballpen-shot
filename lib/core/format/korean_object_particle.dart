/// 숫자 뒤 목적격 조사: 1 > "을", 2 > "를" (읽는 소리의 받침 기준)
abstract final class KoreanObjectParticle {
  // 소리가 모음으로 끝나는 끝자리: 이(2), 사(4), 오(5), 구(9)
  static const Set<int> _vowelEndingLastDigits = <int>{2, 4, 5, 9};

  static String afterNumber(int number) =>
      _vowelEndingLastDigits.contains(number.abs() % 10) ? '를' : '을';
}
