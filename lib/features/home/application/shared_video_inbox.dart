import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/application/shared_video_batch.dart';
import 'package:ballpen_shot/features/home/data/method_channel_shared_video_inbox.dart';

/// 네이티브 공유 받기 상태: 복사 중 여부, 진행률(0..100, 모르면 null), 새로 도착한 묶음
typedef SharedVideoInboxState = ({
  bool isCopying,
  int? copyPercent,
  List<SharedVideoBatch> batches,
});

/// 다른 앱에서 공유받은 영상함 (#332)
abstract interface class SharedVideoInbox {
  /// 상태가 바뀔 때마다 (값은 takeState 로 읽음)
  Stream<void> get changes;

  /// 지금 상태 읽기 (돌려준 묶음은 영상함에서 빠짐)
  Future<SharedVideoInboxState> takeState();
}

/// 공유 받기를 지원하는 환경인지
final isSharedVideoSupportedProvider = Provider<bool>(
  (Ref ref) =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS),
);

final sharedVideoInboxProvider = Provider<SharedVideoInbox>(
  (Ref ref) => MethodChannelSharedVideoInbox(),
);
