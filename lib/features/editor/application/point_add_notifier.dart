import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';

final pointAddProvider = NotifierProvider.autoDispose<PointAddNotifier, bool>(
  PointAddNotifier.new,
);

/// 기존 선에 점 추가 중인지: 켜진 동안 영상을 누르면 지금 장면에 점 추가
/// 타구·탭·옵션 판이 바뀌면 자동으로 끔 (편집 화면을 닫으면 함께 버려짐)
class PointAddNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.listen(
      editorProvider.select(
        (state) => (
          state.selectedFlightIndex,
          state.selectedTab,
          state.isOptionSheetOpen,
        ),
      ),
      (previous, next) => state = false,
    );
    return false;
  }

  void start() => state = true;

  void finish() => state = false;
}
