import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 결과를 본 분석 묶음 번호 (null: 아직 없음). 끝난 카드는 보면 사라짐
final seenAnalysisBatchProvider =
    NotifierProvider<SeenAnalysisBatchNotifier, int?>(
      SeenAnalysisBatchNotifier.new,
    );

class SeenAnalysisBatchNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void markSeen(int batchNumber) => state = batchNumber;
}
