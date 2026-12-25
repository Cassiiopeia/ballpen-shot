import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/new_shot_mirror_notifier.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';

/// 샷 없는 새 편집 대상: 기본 스타일, 설정의 좌우 반전
Future<EditorSession> createNewVideoSession(
  WidgetRef ref,
  String? sourceVideoPath, {
  AnalysisJob? finishedJob,
}) async {
  final bool isMirrored = await ref
      .read(newShotMirrorProvider.notifier)
      .readIsMirrored();
  return EditorSession.newVideo(
    sourceVideoPath: sourceVideoPath,
    defaultStyle: ref.read(newVideoStyleProvider),
    isMirrored: isMirrored,
    analysisResult: finishedJob?.autoTrackResult,
  );
}
