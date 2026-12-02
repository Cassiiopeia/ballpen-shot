import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 글을 임시 파일로 써서 공유 시트로 내보냄 (로그 파일, 진단 JSON)
class DevTextFileSharer {
  const DevTextFileSharer();

  /// 임시 폴더에 fileName 으로 저장 > 공유 시트
  Future<void> share({required String fileName, required String text}) async {
    final Directory directory = await getTemporaryDirectory();
    final File file = File('${directory.path}/$fileName');
    await file.writeAsString(text);
    await SharePlus.instance.share(
      ShareParams(files: <XFile>[XFile(file.path)]),
    );
  }
}
