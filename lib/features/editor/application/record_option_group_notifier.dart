import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 기록 묶음 7개: scorecard 스코어, number 비거리·비행 시간, shape 모양, size 크기, label 라벨, distance 거리, tee 타석
enum RecordOptionGroup { scorecard, number, shape, size, label, distance, tee }

/// 기록 탭에서 고른 묶음 (필름의 보이는 구간 손잡이가 스코어 묶음에서만 나옴)
final recordOptionGroupProvider =
    NotifierProvider.autoDispose<RecordOptionGroupNotifier, RecordOptionGroup>(
      RecordOptionGroupNotifier.new,
    );

class RecordOptionGroupNotifier extends Notifier<RecordOptionGroup> {
  @override
  RecordOptionGroup build() => RecordOptionGroup.scorecard;

  void select(RecordOptionGroup group) => state = group;
}
