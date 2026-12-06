import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 분석 실패 알림 (#248): 영상 경로, 계기(queueJobFailed·editorAnalysisFailed), 실패 사유 이름, 오류, 그때 대기열 작업 요약(대기열 밖이면 null)
typedef AnalysisFailureCallback =
    void Function({
      required String videoPath,
      required String trigger,
      required String failureReasonName,
      required Object error,
      List<Map<String, Object?>>? queueJobs,
    });

/// 분석 실패를 받는 쪽 (현장 피드백 빌드가 자동 전송으로 교체, 그 밖에는 null)
final analysisFailureCallbackProvider = Provider<AnalysisFailureCallback?>(
  (Ref ref) => null,
);
