import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';

/// 영상 위 타구·상황 줄의 검정 반투명 알약 (#407): 영상 위에서도 읽히게 함
/// isFullWidth 가 false 면 내용 폭만큼(칩, 영상 가운데 정렬), true 면 가득 (#414)
class EditorContextPlate extends StatelessWidget {
  const EditorContextPlate({
    super.key,
    required this.isFullWidth,
    required this.child,
  });

  final bool isFullWidth;
  final Widget child;

  /// 상황이 바뀌는 동안에도 칩이 가운데에 있게 (AnimatedSwitcher.layoutBuilder)
  static Widget layoutSwitchingPlates(
    Widget? currentPlate,
    List<Widget> previousPlates,
  ) {
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[...previousPlates, ?currentPlate],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget plate = BsPanel(
      style: BsSurfaceStyle.videoOverlay,
      // 한 줄 높이의 절반: 한 줄이면 알약, 두 줄로 늘면 판 모서리
      radius: BsSizes.editorVideoContextStripHeight / 2,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: BsSizes.editorVideoContextStripHeight,
        ),
        child: child,
      ),
    );
    return Align(
      alignment: Alignment.center,
      widthFactor: isFullWidth ? null : 1,
      child: isFullWidth
          ? SizedBox(width: double.infinity, child: plate)
          : plate,
    );
  }
}
