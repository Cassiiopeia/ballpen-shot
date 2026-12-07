import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// 자식 크기 알림: 처음 배치와 크기가 바뀔 때마다 다음 프레임에 한 번 (배치 중 상태 변경 금지)
class EditorSizeReporter extends SingleChildRenderObjectWidget {
  const EditorSizeReporter({
    super.key,
    required this.onSizeChanged,
    super.child,
  });

  final ValueChanged<Size> onSizeChanged;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onSizeChanged);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderSizeReporter).onSizeChanged = onSizeChanged;
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onSizeChanged);

  ValueChanged<Size> onSizeChanged;
  Size? _reportedSize;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _reportedSize) return;
    final Size laidOutSize = size;
    _reportedSize = laidOutSize;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached) onSizeChanged(laidOutSize);
    });
  }
}
