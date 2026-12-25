import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_platform.dart';
import 'package:ballpen_shot/features/library/presentation/shot_date_labels.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_session.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_tile_preview.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 목록 왼쪽 그림: 샷이면 샷 미리보기, 아니면 영상 아이콘
class AnalysisJobLeading extends StatelessWidget {
  const AnalysisJobLeading({
    super.key,
    required this.shot,
    this.thumbnailFilePath,
  });

  final Shot? shot;
  final String? thumbnailFilePath;

  @override
  Widget build(BuildContext context) {
    final Shot? shot = this.shot;
    if (shot == null) {
      return const ColoredBox(
        color: BsColors.surface,
        child: Icon(
          Icons.movie_outlined,
          size: BsSizes.iconSmall,
          color: BsColors.textSecondary,
        ),
      );
    }
    return ShotTilePreview(shot: shot, thumbnailFilePath: thumbnailFilePath);
  }
}

/// 지금 이어 가기 방식 > 앱 밖 분석 안내 (이어 가는 방식일 때만 "계속"을 약속)
String readAnalysisBackgroundLine(AppLocalizations texts, WidgetRef ref) =>
    ref.read(analysisContinuationSessionProvider).mode ==
        AnalysisContinuationMode.continued
    ? texts.commonAnalysisContinues
    : texts.commonAnalysisNeedsApp;

/// 분석 목록 제목: 샷이면 샷 이름, 아니면 파일 이름
String readAnalysisJobTitle(
  AppLocalizations texts,
  AnalysisJob job, {
  required Shot? shot,
  required List<Shot>? libraryShots,
}) => shot == null
    ? job.fileName
    : ShotDateLabels.formatDistinctShotTitle(
        texts,
        shot,
        libraryShots ?? <Shot>[shot],
      );
