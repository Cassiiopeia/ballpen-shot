import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';

// isolate 작업 기록 이름 머리글: "isolate.flightAlign" (호출 지점별로 현장 기록 work 에 따로 쌓임, #320)
const String isolateWorkNamePrefix = 'isolate.';

/// compute 와 같은 모양 + 호출 지점 이름별 isolate 작업 시간 분석 계측 (받는 쪽이 없으면 compute 그대로)
Future<R> tracedCompute<M, R>(
  ComputeCallback<M, R> callback,
  M message, {
  required String workName,
}) => AnalysisTrace.timeWork(
  '$isolateWorkNamePrefix$workName',
  () => compute(callback, message),
);
