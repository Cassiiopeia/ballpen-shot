import 'dart:async';

import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/presentation/design/components/bs_light_sweep.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 시트 위 장면: 지금 분석 중인 영상의 실제 장면, 공을 찾으면 찾은 선을 잠깐 보인 뒤 다음 영상
/// (끝난 묶음은 마지막으로 찾은 영상)
class AnalysisShotPreview extends StatefulWidget {
  const AnalysisShotPreview({
    super.key,
    required this.summary,
    required this.buildPreview,
    this.isPaused = false,
  });

  // 메모리를 기다리며 멈춘 동안은 빛도 멈춤
  final bool isPaused;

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
    final Widget scene = AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      child: KeyedSubtree(
        key: ValueKey<int>(job.id),
        child: Center(child: widget.buildPreview(job)),
      ),
    );
    final bool isSearching =
        !widget.isPaused && widget.summary.analyzingJob?.id == job.id;
    return SizedBox(
      height: BsSizes.analysisStageHeight,
      child: ColoredBox(
        color: BsColors.renderStage,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // 찾는 동안에만 빛 한 줄기 (진행률을 꾸며 내지 않음)
            isSearching ? BsLightSweep(child: scene) : scene,
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: BsSizes.analysisStageFadeHeight,
              child: _StageFade(),
            ),
          ],
        ),
      ),
    );
  }
}

/// 장면 아래쪽이 시트 바탕에 녹아 제목과 이어짐
class _StageFade extends StatelessWidget {
  const _StageFade();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[BsColors.transparent, BsColors.background],
      ),
    ),
  );
}
