import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/analysis_job_leading.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/analysis_search_stage.dart';

/// 분석 작업의 그림: 작은 그림(카드·목록), 시트 장면(영상 비율의 첫 장면 + 찾은 선)
class HomeJobImages {
  const HomeJobImages({required this.findShot, required this.resolveFilePath});

  final Shot? Function(AnalysisJob job) findShot;
  final String? Function(String? relativePath) resolveFilePath;

  Widget buildLeading(AnalysisJob job) {
    final Shot? shot = findShot(job);
    return AnalysisJobLeading(
      shot: shot,
      thumbnailFilePath: resolveFilePath(shot?.thumbnailRelativePath),
    );
  }

  /// 샷이나 첫 장면이 없으면 작은 그림
  Widget buildPreview(AnalysisJob job, {required bool isSearching}) {
    final Shot? shot = findShot(job);
    final String? thumbnailFilePath = resolveFilePath(
      shot?.thumbnailRelativePath,
    );
    if (shot == null || thumbnailFilePath == null) {
      return Center(child: buildLeading(job));
    }
    return AnalysisSearchStage(
      shot: shot,
      thumbnailFilePath: thumbnailFilePath,
      isSearching: isSearching,
    );
  }
}
