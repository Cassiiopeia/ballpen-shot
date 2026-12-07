import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 앱 밖 이어 가기 바뀜 알림 (#281): 방식 이름(continued·limited·unavailable), 못 이어 가는 사유 (이어 가면 null)
typedef AnalysisContinuationChangedCallback =
    void Function({required String modeName, String? unavailableReason});

/// 이어 가기 바뀜을 받는 쪽 (현장 피드백 빌드가 기록기로 교체, 그 밖에는 null)
final analysisContinuationChangedCallbackProvider =
    Provider<AnalysisContinuationChangedCallback?>((Ref ref) => null);
