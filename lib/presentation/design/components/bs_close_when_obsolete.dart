import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// 배경 일이 끝나 물음이 뜻을 잃으면 자기가 든 대화상자를 false 로 닫음
/// isObsolete 가 null 이면 아무것도 하지 않음
class BsCloseWhenObsolete extends StatefulWidget {
  const BsCloseWhenObsolete({
    super.key,
    required this.isObsolete,
    required this.child,
  });

  final ValueListenable<bool>? isObsolete;
  final Widget child;

  @override
  State<BsCloseWhenObsolete> createState() => _BsCloseWhenObsoleteState();
}

class _BsCloseWhenObsoleteState extends State<BsCloseWhenObsolete> {
  @override
  void initState() {
    super.initState();
    widget.isObsolete?.addListener(_closeIfObsolete);
    // 뜨기 전에 이미 끝난 경우
    WidgetsBinding.instance.addPostFrameCallback((_) => _closeIfObsolete());
  }

  @override
  void dispose() {
    widget.isObsolete?.removeListener(_closeIfObsolete);
    super.dispose();
  }

  /// 맨 위면 움직임과 함께 닫고, 위에 다른 화면이 있으면 자기만 뺌
  void _closeIfObsolete() {
    if (!mounted || widget.isObsolete?.value != true) return;
    final ModalRoute<Object?>? route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final NavigatorState navigator = Navigator.of(context);
    if (route.isCurrent) {
      navigator.pop(false);
    } else {
      navigator.removeRoute(route, false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
