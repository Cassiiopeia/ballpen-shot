import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 잠긴 선 미리 보기: 화면의 선 그리기만 잠깐 이 값으로 (null: 실제 값)
/// 편집 상태·저장값·내보내기는 이 값을 읽지 않음
final lockedStylePreviewProvider =
    NotifierProvider<LockedStylePreviewNotifier, TrajectoryStyle?>(
      LockedStylePreviewNotifier.new,
    );

class LockedStylePreviewNotifier extends Notifier<TrajectoryStyle?> {
  @override
  TrajectoryStyle? build() => null;

  void show(TrajectoryStyle style) => state = style;

  void clear() => state = null;
}
