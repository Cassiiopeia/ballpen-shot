import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 자식 높이 알림: 배치 결과가 바뀔 때마다 그 프레임이 끝난 뒤 onHeightChanged
class BsHeightReporter extends SingleChildRenderObjectWidget {
  const BsHeightReporter({
    super.key,
    required this.onHeightChanged,
    required super.child,
  });

  final ValueChanged<double> onHeightChanged;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReporter(onHeightChanged);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) =>
      (renderObject as _RenderHeightReporter).onHeightChanged = onHeightChanged;
}

class _RenderHeightReporter extends RenderProxyBox {
  _RenderHeightReporter(this.onHeightChanged);

  ValueChanged<double> onHeightChanged;
  double? _reportedHeight;

  @override
  void performLayout() {
    super.performLayout();
    final double height = size.height;
    if (height == _reportedHeight) return;
    _reportedHeight = height;
    // 배치 중에는 상태를 바꿀 수 없어 프레임 뒤에 알림
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeightChanged(height);
    });
  }
}
