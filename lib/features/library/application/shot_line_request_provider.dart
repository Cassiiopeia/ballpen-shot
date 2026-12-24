import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/domain/shot_line_change.dart';

/// 설정 "기존 샷에도 적용" > 보관함 선택 모드로 넘기는 선 (null: 요청 없음, 보관함이 받으면 비움)
final shotLineRequestProvider =
    NotifierProvider<ShotLineRequestNotifier, ShotLineChange?>(
      ShotLineRequestNotifier.new,
    );

class ShotLineRequestNotifier extends Notifier<ShotLineChange?> {
  @override
  ShotLineChange? build() => null;

  void request(ShotLineChange change) => state = change;

  void clear() => state = null;
}
