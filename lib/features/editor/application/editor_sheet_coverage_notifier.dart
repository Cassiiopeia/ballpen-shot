import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 결과를 뒤에서 보며 입력하는 시트가 화면 아래를 가린 높이 (0 = 없음) > 편집 화면이 영상을 그 위로 맞춤
final editorSheetCoverageProvider =
    NotifierProvider.autoDispose<EditorSheetCoverageNotifier, double>(
      EditorSheetCoverageNotifier.new,
    );

class EditorSheetCoverageNotifier extends Notifier<double> {
  @override
  double build() => 0;

  void cover(double heightPixels) => state = heightPixels;

  void clear() => state = 0;
}
