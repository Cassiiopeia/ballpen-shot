import 'dart:convert';
import 'dart:io';

/// 파일 > UTF-8 글 (깨진 바이트는 FormatException)
/// readAsString 은 깨진 바이트에 FileSystemException 을 던져 깨진 파일 처리를 건너뜀
Future<String> readUtf8Text(File file) async =>
    utf8.decode(await file.readAsBytes());

/// JSON 파일 > 값 (깨진 파일은 null)
Future<Object?> readJsonFileOrNull(File file) async {
  try {
    return jsonDecode(await readUtf8Text(file));
  } on FormatException {
    return null;
  }
}
