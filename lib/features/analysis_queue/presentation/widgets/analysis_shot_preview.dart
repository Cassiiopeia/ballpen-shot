import 'dart:async';

import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 시트 위 장면: 지금 분석 중인 영상의 실제 장면, 공을 찾으면 찾은 선을 잠깐 보인 뒤 다음 영상
/// (끝난 묶음은 마지막으로 찾은 영상)
class AnalysisShotPreview extends StatefulWidget {
  const AnalysisShotPreview({
    super.key,
    required this.summary,
    required this.buildPreview,
  });

  final AnalysisQueueSummary summary;
  final Widget Function(AnalysisJob job) buildPreview;

  @override
  State<AnalysisShotPreview> createState() => _AnalysisShotPreviewState();
}

class _AnalysisShotPreviewState extends State<AnalysisShotPreview> {
  // 찾은 선을 보여 주려고 붙잡은 영상 (null: 붙잡지 않음)
  int? _heldJobId;
  Timer? _holdTimer;

  @override
  void didUpdateWidget(AnalysisShotPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final int? previousJobId = oldWidget.summary.analyzingJob?.id;
    final AnalysisJob? finished = widget.summary.batchJobs
        .where((AnalysisJob job) => job.id == previousJobId && _isFound(job))
        .firstOrNull;
    if (finished == null) return;
    _holdTimer?.cancel();
    _heldJobId = finished.id;
    _holdTimer = Timer(BsMotion.foundLineHold, () {
      if (mounted) setState(() => _heldJobId = null);
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  static bool _isFound(AnalysisJob job) =>
      job.outcome == AnalysisJobOutcome.foundShots;

  AnalysisJob get _shownJob {
    final List<AnalysisJob> jobs = widget.summary.batchJobs;
    return jobs.where((AnalysisJob job) => job.id == _heldJobId).firstOrNull ??
        widget.summary.analyzingJob ??
        jobs.where(_isFound).lastOrNull ??
        jobs.last;
  }

  @override
  Widget build(BuildContext context) {
    final AnalysisJob job = _shownJob;
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.card),
      child: ColoredBox(
        color: BsColors.surface,
        child: SizedBox(
          height: BsSizes.analysisSceneHeight,
          child: AnimatedSwitcher(
            duration: BsMotion.resolve(context, BsMotion.normal),
            child: KeyedSubtree(
              key: ValueKey<int>(job.id),
              child: Center(child: widget.buildPreview(job)),
            ),
          ),
        ),
      ),
    );
  }
}
