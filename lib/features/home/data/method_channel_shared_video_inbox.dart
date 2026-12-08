import 'dart:async';

import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/home/application/shared_video_batch.dart';
import 'package:ballpen_shot/features/home/application/shared_video_inbox.dart';

/// 네이티브 채널 기반 공유 영상함 (#332)
/// 메서드·키 이름은 android SharedVideoChannel.kt, ios SharedVideoChannel.swift 와 같아야 함
class MethodChannelSharedVideoInbox implements SharedVideoInbox {
  MethodChannelSharedVideoInbox() {
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'changed') _changeController.add(null);
    });
  }

  static const String _logTag = 'shared video';
  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.sharedVideo,
  );
  static const SharedVideoInboxState _emptyState = (
    isCopying: false,
    copyPercent: null,
    batches: <SharedVideoBatch>[],
  );

  final StreamController<void> _changeController =
      StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changeController.stream;

  /// 채널이 없거나 실패하면 빈 상태
  @override
  Future<SharedVideoInboxState> takeState() async {
    try {
      final Map<Object?, Object?>? response = await _channel
          .invokeMapMethod<Object?, Object?>('takeState');
      if (response == null) return _emptyState;
      final Object? copyPercent = response['copyPercent'];
      final Object? batches = response['batches'];
      return (
        isCopying: response['isCopying'] == true,
        copyPercent: copyPercent is int ? copyPercent : null,
        batches: <SharedVideoBatch>[
          if (batches is List)
            for (final Object? batch in batches)
              if (batch is Map) SharedVideoBatch.fromMap(batch),
        ],
      );
    } on MissingPluginException {
      return _emptyState;
    } on PlatformException catch (error) {
      AppLogger.warning(_logTag, 'take state failed', error: error);
      return _emptyState;
    }
  }
}
