/// 판단값 JSON 값 읽기: 빠진 값·다른 형식은 null 또는 빈 목록 (옛 판·깨진 파일도 읽히게)
abstract final class JudgementJsonValues {
  static double? readDouble(Object? jsonValue) =>
      jsonValue is num && jsonValue.isFinite ? jsonValue.toDouble() : null;

  static int? readInt(Object? jsonValue) => jsonValue is int ? jsonValue : null;

  static String? readString(Object? jsonValue) =>
      jsonValue is String ? jsonValue : null;

  /// true 만 true (빠진 값·다른 형식은 false)
  static bool isTrueValue(Object? jsonValue) => jsonValue == true;

  /// 문자열 목록 (문자열이 아닌 항목은 버림)
  static List<String> readStringList(Object? jsonValue) => jsonValue is List
      ? List<String>.unmodifiable(jsonValue.whereType<String>())
      : const <String>[];

  /// 이름 > 정수 맵 (정수가 아닌 값은 버림)
  static Map<String, int> readIntMap(Object? jsonValue) {
    if (jsonValue is! Map) return const <String, int>{};
    return Map<String, int>.unmodifiable(<String, int>{
      for (final MapEntry<Object?, Object?> entry in jsonValue.entries)
        if (entry.key is String && entry.value is int)
          entry.key! as String: entry.value! as int,
    });
  }
}
