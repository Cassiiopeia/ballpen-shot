import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';

/// compute 와 같은 모양 + isolate 작업 시간 분석 계측 (받는 쪽이 없으면 compute 그대로)
Future<R> tracedCompute<M, R>(ComputeCallback<M, R> callback, M message) =>
    AnalysisTrace.timeWork('isolate', () => compute(callback, message));
