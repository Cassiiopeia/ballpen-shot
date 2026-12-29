import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';

import '../../application/app_update_controller.dart';
import '../../application/app_update_providers.dart';
import '../pages/app_update_page.dart';

/// 새 버전 안내 연결: 홈이 열리거나 앱으로 돌아오면 확인 > 홈이 맨 앞이고 진행 중인 일이 없을 때 안내 화면
class AppUpdateHost extends ConsumerStatefulWidget {
  const AppUpdateHost({
    super.key,
    required this.isEnabled,
    required this.child,
  });

  final bool isEnabled;
  final Widget child;

  @override
  ConsumerState<AppUpdateHost> createState() => _AppUpdateHostState();
}

class _AppUpdateHostState extends ConsumerState<AppUpdateHost> {
  late final AppLifecycleListener _lifecycle;
  bool _isPageOpen = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    if (widget.isEnabled) _checkAfterFrame();
  }

  @override
  void didUpdateWidget(AppUpdateHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isEnabled && !oldWidget.isEnabled) _checkAfterFrame();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _checkAfterFrame() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());

  void _check() {
    if (!mounted || !widget.isEnabled) return;
    unawaited(ref.read(appUpdateProvider.notifier).check());
  }

  /// 띄울 조건: 안내할 것이 있고, 닫아 두지 않았고, 진행 중인 일이 없고, 홈이 맨 앞
  Future<void> _openPageIfReady() async {
    final AppUpdateState? update = ref.read(appUpdateProvider);
    if (!mounted || _isPageOpen || !widget.isEnabled) return;
    if (update == null || update.isHidden || ref.read(isAppBusyProvider)) {
      return;
    }
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _isPageOpen = true;
    await Navigator.of(context).push(
      BsFadeScaleRoute<void>(
        canSwipeBack: false,
        builder: (_) => const AppUpdatePage(),
      ),
    );
    _isPageOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    // 상태·바쁨·홈이 맨 앞인지가 바뀔 때마다 다시 판단
    ref.watch(appUpdateProvider);
    ref.watch(isAppBusyProvider);
    ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPageIfReady());
    return widget.child;
  }
}
