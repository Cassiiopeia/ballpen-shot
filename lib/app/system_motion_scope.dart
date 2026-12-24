import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';

/// Android '애니메이션 제거'를 앱 전체 동작 줄이기에 반영 (#751)
/// 시작할 때와 앱으로 돌아올 때 읽어 MediaQuery.disableAnimations 에 더함
class SystemMotionScope extends StatefulWidget {
  const SystemMotionScope({super.key, required this.child});

  final Widget child;

  @override
  State<SystemMotionScope> createState() => _SystemMotionScopeState();
}

class _SystemMotionScopeState extends State<SystemMotionScope> {
  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.appSettings,
  );
  static const String _methodName = 'isAnimationRemoved';

  late final AppLifecycleListener _resumeListener;
  bool _isAnimationRemoved = false;

  @override
  void initState() {
    super.initState();
    _resumeListener = AppLifecycleListener(onResume: () => unawaited(_read()));
    unawaited(_read());
  }

  Future<void> _read() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final bool isRemoved =
          await _channel.invokeMethod<bool>(_methodName) ?? false;
      if (mounted && isRemoved != _isAnimationRemoved) {
        setState(() => _isAnimationRemoved = isRemoved);
      }
    } on Exception catch (error) {
      AppLogger.warning('system motion', 'read failed', error: error);
    }
  }

  @override
  void dispose() {
    _resumeListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData data = MediaQuery.of(context);
    return MediaQuery(
      data: data.copyWith(
        disableAnimations: data.disableAnimations || _isAnimationRemoved,
      ),
      child: widget.child,
    );
  }
}
