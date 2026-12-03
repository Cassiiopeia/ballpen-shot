import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';

final devAnalysisActionsProvider = Provider<DevAnalysisActions>(
  (Ref ref) => DevAnalysisActions(ref),
);

/// 분석 도구 동작: 지금 편집 중인 영상 다시 분석
class DevAnalysisActions {
  const DevAnalysisActions(this._ref);

  final Ref _ref;

  /// 다시 분석할 수 있는 편집 대상인지: 저장된 샷이고 영상 경로가 있음
  bool get canReanalyzeCurrentVideo {
    final EditorSession session = _ref.read(editorSessionProvider);
    return session.shotId != null && session.analysisVideoPath != null;
  }

  /// 편집 중인 저장 샷을 대기열 맨 앞에 다시 넣기 (canReanalyzeCurrentVideo 일 때만)
  void reanalyzeCurrentVideo() {
    final EditorSession session = _ref.read(editorSessionProvider);
    final String? shotId = session.shotId;
    final String? videoPath = session.analysisVideoPath;
    if (shotId == null || videoPath == null) return;
    _ref
        .read(analysisQueueProvider.notifier)
        .enqueueForShot(
          shotId: shotId,
          videoPath: videoPath,
          shouldRunNext: true,
        );
    AppLogger.info('dev analysis', 're-analysis requested');
  }
}
