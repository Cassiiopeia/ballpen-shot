import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 재시도 상한으로 실패 처리된 샷 알림: 영상 경로, 시도 횟수, 실패 사유 이름
typedef RetryExhaustedCallback =
    void Function({
      required String videoPath,
      required int attemptCount,
      required String failureReasonName,
    });

/// 상한 실패 알림을 받는 쪽 (현장 피드백 빌드가 교체, 그 밖에는 null)
final retryExhaustedCallbackProvider = Provider<RetryExhaustedCallback?>(
  (Ref ref) => null,
);
