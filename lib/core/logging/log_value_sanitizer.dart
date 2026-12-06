/// 로그에 넣을 외부 입력값 정리: 이메일·경로 폴더 가림, 제어문자·비ASCII 치환, 길이 제한
abstract final class LogValueSanitizer {
  // 한 줄 최대 길이
  static const int maximumLength = 300;
  // 경로의 폴더 부분 (/a/b/ 또는 C:\a\b\) 은 파일 이름만 남기고 가림
  static final RegExp _directoryPattern = RegExp(
    r'''(?:[A-Za-z]:)?[\\/](?:[^\s\\/'":,;()\[\]]+[\\/])+''',
  );
  // 이메일 주소
  static final RegExp _emailPattern = RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+');
  // 제어문자 (줄바꿈 포함)
  static final RegExp _controlCharacterPattern = RegExp(r'[\x00-\x1F\x7F]');
  // 제어문자와 ASCII 범위 밖 문자 (한글 파일명 등 개인 정보가 될 수 있는 값)
  static final RegExp _unsafeCharacterPattern = RegExp(r'[^\x20-\x7E]');
  // 위와 같되 줄바꿈·탭은 허용 (여러 줄 스택)
  static final RegExp _unsafeMultilineCharacterPattern = RegExp(
    r'[^\x20-\x7E\n\t]',
  );

  /// 값 > 한 줄 안전 문자열
  static String sanitize(Object? value) {
    final String cleaned = '$value'
        .replaceAll(_emailPattern, '<email>')
        .replaceAll(_directoryPattern, '<dir>/')
        .replaceAll(_unsafeCharacterPattern, '?');
    return cleaned.length <= maximumLength
        ? cleaned
        : '${cleaned.substring(0, maximumLength)}...';
  }

  /// 사용자가 직접 보내는 진단용: 한글 등 유니코드는 유지, 이메일·폴더 경로·제어문자는 제거, 길이 제한
  static String sanitizeKeepingUnicode(Object? value) {
    final String cleaned = '$value'
        .replaceAll(_emailPattern, '<email>')
        .replaceAll(_directoryPattern, '<dir>/')
        .replaceAll(_controlCharacterPattern, ' ');
    return cleaned.length <= maximumLength
        ? cleaned
        : '${cleaned.substring(0, maximumLength)}...';
  }

  /// 여러 줄 진단값(크래시 스택): 줄바꿈 유지, 이메일·폴더 경로 가림, 그 외 제어문자·비ASCII 치환, 길이 제한
  static String sanitizeMultiline(Object? value, {required int maximumLength}) {
    final String cleaned = '$value'
        .replaceAll(_emailPattern, '<email>')
        .replaceAll(_directoryPattern, '<dir>/')
        .replaceAll(_unsafeMultilineCharacterPattern, '?');
    return cleaned.length <= maximumLength
        ? cleaned
        : '${cleaned.substring(0, maximumLength)}...';
  }

  /// 파일 경로 > 파일 이름 (폴더 제거: /a/b/swing.mp4 > swing.mp4)
  static String fileNameOf(String filePath) {
    final int separatorPosition = filePath.lastIndexOf(RegExp(r'[\\/]'));
    return sanitizeKeepingUnicode(filePath.substring(separatorPosition + 1));
  }

  /// 파일 경로 > 로그용 설명 (폴더·파일명은 남기지 않고 확장자만: /a/b/swing.mp4 > video.mp4)
  static String describeVideoFile(String videoPath) {
    final int dotPosition = videoPath.lastIndexOf('.');
    final bool hasExtension =
        dotPosition > videoPath.lastIndexOf('/') &&
        dotPosition > videoPath.lastIndexOf('\\');
    return hasExtension
        ? 'video${sanitize(videoPath.substring(dotPosition))}'
        : 'video';
  }
}
