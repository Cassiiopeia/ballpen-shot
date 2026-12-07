import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_log.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_judgement.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';

/// 편집 중 영상의 분석 판단값: 이 프로세스의 최근 판단값 우선 > 저장된 샷이면 샷 폴더 파일 (#69)
/// 분석 상태가 바뀔 때마다 다시 읽음 (판단값 보관소는 알림이 없음), 없으면 null
final editorAnalysisJudgementProvider =
    FutureProvider.autoDispose<AnalysisJudgement?>((Ref ref) async {
      final ({String? videoPath, String? shotId}) target = ref.watch(
        editorSessionProvider.select(
          (EditorSession session) =>
              (videoPath: session.analysisVideoPath, shotId: session.shotId),
        ),
      );
      ref.watch(
        autoTrackProvider.select((AutoTrackState state) => state.status),
      );
      final String? videoPath = target.videoPath;
      final AnalysisJudgement? recentJudgement = videoPath == null
          ? null
          : AnalysisJudgementLog.findLatestFor(videoPath);
      if (recentJudgement != null) return recentJudgement;
      final String? shotId = target.shotId;
      if (shotId == null) return null;
      return AnalysisJudgement.fromJson(
        await ref.read(shotRepositoryProvider).loadAnalysisJudgement(shotId),
      );
    });
