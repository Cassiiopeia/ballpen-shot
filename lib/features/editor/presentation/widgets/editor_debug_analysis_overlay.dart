import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_summary_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 디버그 모드 분석 판단값 패널: 후보별 시각·종류·타구 모양·신뢰도·타구음 점수, 건전성(방향 포함)·판정(강등 사유), 정지 물체 판정
/// 값은 의견 보내기 진단과 같은 원본(DiagnosticSummaryLog)에서 읽음, 터치는 아래 캔버스로 통과
class EditorDebugAnalysisOverlay extends ConsumerWidget {
  const EditorDebugAnalysisOverlay({super.key});

  static const String title = '분석 판단';
  static const String noRecordLabel = '이 영상의 분석 기록 없음';
  // 패널 최대 폭 (캔버스 폭 대비)
  static const double _maximumWidthFactor = 0.78;
  // 보여 주는 최대 후보 수 (나머지는 개수만)
  static const int _maximumCandidateCount = 4;
  // 값이 없을 때 (요약 줄 길이 제한으로 잘린 경우 등)
  static const String _missingLabel = '-';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? videoPath = ref.watch(
      editorSessionProvider.select(
        (EditorSession session) => session.analysisVideoPath,
      ),
    );
    // 분석 상태가 바뀔 때마다 최신 요약 다시 읽기 (요약 보관소는 알림이 없음)
    ref.watch(autoTrackProvider.select((AutoTrackState state) => state.status));
    final AnalysisDiagnosticsSnapshot? snapshot = videoPath == null
        ? null
        : AnalysisDiagnosticsSummaryReader.findLatestFor(videoPath);
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topLeft,
        child: FractionallySizedBox(
          widthFactor: _maximumWidthFactor,
          child: Padding(
            padding: const EdgeInsets.all(BsSpacing.sm),
            child: BsPanel(
              radius: BsRadius.sm,
              padding: const EdgeInsets.all(BsSpacing.sm),
              child: _buildContent(snapshot),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(AnalysisDiagnosticsSnapshot? snapshot) {
    final List<AnalysisCandidateDiagnostics> candidates =
        snapshot?.candidates ?? const <AnalysisCandidateDiagnostics>[];
    final int hiddenCandidateCount = candidates.length - _maximumCandidateCount;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(title, style: BsTypography.label),
        if (snapshot == null) _buildSecondaryText(noRecordLabel),
        if (snapshot?.soundLine case final String soundLine)
          _buildSecondaryText(soundLine),
        if (snapshot?.resultLine case final String resultLine)
          _buildSecondaryText(resultLine),
        for (final AnalysisCandidateDiagnostics candidate in candidates.take(
          _maximumCandidateCount,
        ))
          _buildCandidate(candidate),
        if (hiddenCandidateCount > 0)
          _buildSecondaryText('+$hiddenCandidateCount'),
      ],
    );
  }

  /// 후보 두 줄: 시각·종류·모양·신뢰도·타구음 / 건전성 > 판정 / 정지 물체 판정
  Widget _buildCandidate(AnalysisCandidateDiagnostics candidate) {
    return Padding(
      padding: const EdgeInsets.only(top: BsSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${candidate.timeLabel ?? _missingLabel}'
            ' · ${candidate.kindName ?? _missingLabel}'
            '${candidate.shapeName == null ? '' : ' · ${candidate.shapeName}'}'
            ' · 신뢰도 ${candidate.confidenceLabel ?? _missingLabel}'
            ' · 타구음 ${candidate.clickScoreLabel ?? _missingLabel}',
            style: BsTypography.caption,
          ),
          _buildSecondaryText(
            '건전성 ${candidate.sanityLabel ?? _missingLabel}'
            ' > ${candidate.decision ?? _missingLabel}',
          ),
          if (candidate.restObjectLabel case final String restObjectLabel)
            _buildSecondaryText('정지 물체 $restObjectLabel'),
        ],
      ),
    );
  }

  Widget _buildSecondaryText(String text) {
    return Text(
      text,
      style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
    );
  }
}
