import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_analysis_method_labeler.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_video_info_texts.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 영상 정보 시트: 제목 > 영상 줄 판 > (분석 기록이 있으면) 분석 판
/// 영상 정보가 없는 이전 저장분은 열 때 한 번 읽어 저장 (읽는 동안 회전 표시, 실패 시 한 줄)
class ShotVideoInfoSheet extends ConsumerStatefulWidget {
  const ShotVideoInfoSheet({super.key, required this.shotId});

  final String shotId;

  static Future<void> show(BuildContext context, String shotId) {
    return showBsBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) =>
          ShotVideoInfoSheet(shotId: shotId),
    );
  }

  @override
  ConsumerState<ShotVideoInfoSheet> createState() => _ShotVideoInfoSheetState();
}

class _ShotVideoInfoSheetState extends ConsumerState<ShotVideoInfoSheet> {
  // 이전 저장분 채우기 (저장된 정보가 있으면 바로 끝남)
  late final Future<ShotVideoInfo?> _videoInfoFill = ref
      .read(shotLibraryProvider.notifier)
      .fillMissingVideoInfo(widget.shotId);

  @override
  Widget build(BuildContext context) {
    final Shot? shot = ref.watch(
      shotLibraryProvider.select(
        (AsyncValue<ShotLibraryState> library) =>
            library.value?.findShot(widget.shotId),
      ),
    );
    if (shot == null) return const SizedBox.shrink();
    final List<ShotInfoRow> analysisRows = ShotVideoInfoTexts.buildAnalysisRows(
      shot.analysis,
      toMethodLabel: ref.watch(shotAnalysisMethodLabelerProvider),
    );
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const BsSheetTitle(ShotVideoInfoTexts.title),
          const SizedBox(height: BsSpacing.md),
          _buildGroup(_buildVideoSection(shot)),
          if (analysisRows.isNotEmpty) ...<Widget>[
            const BsSectionLabel(ShotVideoInfoTexts.analysisTitle),
            _buildGroup(Column(children: _buildRows(analysisRows))),
          ],
        ],
      ),
    );
  }

  /// 줄 묶음 판 (시트 안)
  Widget _buildGroup(Widget child) {
    return BsPanel(
      style: BsSurfaceStyle.raised,
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.cardInset,
        vertical: BsSpacing.md,
      ),
      child: child,
    );
  }

  /// 저장된 정보 > 줄, 없으면 채우는 동안 회전 표시 > 채운 정보 또는 실패 그림과 한 줄
  Widget _buildVideoSection(Shot shot) {
    final ShotVideoInfo? savedVideoInfo = shot.videoInfo;
    if (savedVideoInfo != null) {
      return Column(
        children: _buildRows(
          ShotVideoInfoTexts.buildVideoRows(shot, savedVideoInfo),
        ),
      );
    }
    return FutureBuilder<ShotVideoInfo?>(
      future: _videoInfoFill,
      builder: (BuildContext context, AsyncSnapshot<ShotVideoInfo?> snapshot) {
        final ShotVideoInfo? filledVideoInfo = snapshot.data;
        if (filledVideoInfo != null) {
          return Column(
            children: _buildRows(
              ShotVideoInfoTexts.buildVideoRows(shot, filledVideoInfo),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: BsSpacing.lg),
            child: Center(child: TrajectoryLoading(isCompact: true)),
          );
        }
        return Column(
          children: <Widget>[
            const BsIllustration(
              kind: BsIllustrationKind.taskFailed,
              size: BsSizes.sheetIllustration,
            ),
            Text(
              ShotVideoInfoTexts.readFailedMessage,
              textAlign: TextAlign.center,
              style: BsTypography.body.copyWith(color: BsColors.textSecondary),
            ),
          ],
        );
      },
    );
  }

  /// 한 줄: 왼쪽 이름(흐린 색) · 오른쪽 값
  List<Widget> _buildRows(List<ShotInfoRow> rows) {
    return <Widget>[
      for (final ShotInfoRow row in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: BsSpacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                row.label,
                style: BsTypography.body.copyWith(
                  color: BsColors.textSecondary,
                ),
              ),
              const SizedBox(width: BsSpacing.lg),
              Expanded(
                child: Text(
                  row.value,
                  textAlign: TextAlign.end,
                  style: BsTypography.body,
                ),
              ),
            ],
          ),
        ),
    ];
  }
}
