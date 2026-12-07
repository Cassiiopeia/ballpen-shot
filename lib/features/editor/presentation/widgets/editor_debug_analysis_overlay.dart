import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_formatter.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_judgement.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_judgement_provider.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 디버그 모드 분석 판단값 패널: 후보별 시각·프레임·종류·타구 모양·신뢰도·타구음 점수, 건전성, 방향, 판정(강등 사유), 정지 물체 판정
/// 값은 구조화 판단값(최근 분석 > 저장된 샷 파일)에서 읽어 항목마다 줄을 나눔, 터치는 아래 캔버스로 통과
class EditorDebugAnalysisOverlay extends ConsumerWidget {
  const EditorDebugAnalysisOverlay({super.key});

  static const String title = '분석 판단';
  static const String noRecordLabel = '이 영상의 분석 기록 없음';
  // 패널 최대 폭 (캔버스 폭 대비)
  static const double _maximumWidthFactor = 0.78;
  // 보여 주는 최대 후보 수 (나머지는 개수만)
  static const int _maximumCandidateCount = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AnalysisJudgement? judgement = ref
        .watch(editorAnalysisJudgementProvider)
        .value;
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
              child: _buildContent(judgement),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(AnalysisJudgement? judgement) {
    final List<AnalysisCandidateJudgement> candidates =
        judgement?.candidates ?? const <AnalysisCandidateJudgement>[];
    final int hiddenCandidateCount = candidates.length - _maximumCandidateCount;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(title, style: BsTypography.label),
        if (judgement == null) _buildSecondaryText(noRecordLabel),
        if (judgement?.soundLine case final String soundLine)
          _buildSecondaryText(soundLine),
        if (judgement != null)
          _buildSecondaryText(
            AnalysisJudgementFormatter.describeResult(judgement),
          ),
        for (final AnalysisCandidateJudgement candidate in candidates.take(
          _maximumCandidateCount,
        ))
          _buildCandidate(candidate),
        if (hiddenCandidateCount > 0)
          _buildSecondaryText('+$hiddenCandidateCount'),
      ],
    );
  }

  /// 후보 줄: 시각·프레임·종류·모양·신뢰도·타구음 / 건전성 / 방향 / 판정 / 정지 물체 판정 (추적 상세는 개발자 도구 복사본)
  Widget _buildCandidate(AnalysisCandidateJudgement candidate) {
    return Padding(
      padding: const EdgeInsets.only(top: BsSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${candidate.timeSeconds.toStringAsFixed(2)}s'
            '${candidate.frameIndex == null ? '' : ' · 프레임 ${candidate.frameIndex}'}'
            ' · ${candidate.kindName}'
            '${candidate.shapeName == null ? '' : ' · ${candidate.shapeName}'}'
            ' · 신뢰도 ${candidate.confidence.toStringAsFixed(2)}'
            ' · 타구음 ${candidate.clickScore.toStringAsFixed(2)}',
            style: BsTypography.caption,
          ),
          _buildSecondaryText(
            '건전성 ${AnalysisJudgementFormatter.describeSanity(candidate)}',
          ),
          _buildSecondaryText(
            '방향 ${AnalysisJudgementFormatter.describeDirection(candidate)}',
          ),
          _buildSecondaryText('판정 ${candidate.decision}'),
          if (candidate.restObjectDescription case final String restObject)
            _buildSecondaryText('정지 물체 $restObject'),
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
