import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_formatter.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_judgement.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_analysis_actions.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_state_report.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_text_file_sharer_provider.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_inference_accelerator_section.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_text_block.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_toggle_row.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_section.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_judgement_provider.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';

/// 분석 탭: 디버그 오버레이 켬·끔, 마지막 분석·편집 중 영상(저장된 샷 파일 포함) 판단값 보기·복사, 현재 영상 다시 분석, 추론 실행 장치 고르기, 진단 JSON 공유
/// 오버레이는 추적 점, 예측 창, 타구 분류를 편집 화면 위에 표시
class DevAnalysisTab extends ConsumerStatefulWidget {
  const DevAnalysisTab({super.key});

  @override
  ConsumerState<DevAnalysisTab> createState() => _DevAnalysisTabState();
}

class _DevAnalysisTabState extends ConsumerState<DevAnalysisTab> {
  static const String _diagnosticJsonFileName = 'ballpen_shot_diagnostic.json';

  String? _message;

  void _showMessage(String message) {
    if (mounted) setState(() => _message = message);
  }

  Future<void> _copyAnalysisSummary(String? summary) async {
    if (summary == null) return _showMessage('복사할 분석 판단값이 없어요');
    await Clipboard.setData(ClipboardData(text: summary));
    _showMessage('분석 판단값을 복사했어요');
  }

  Future<void> _shareDiagnosticJson() async {
    try {
      await ref
          .read(devTextFileSharerProvider)
          .share(
            fileName: _diagnosticJsonFileName,
            text: ref.read(devStateReportJsonProvider),
          );
    } catch (error) {
      AppLogger.warning(
        'dev tools',
        'diagnostic json share failed',
        error: error,
      );
      _showMessage('진단 JSON을 공유하지 못했어요');
    }
  }

  void _reanalyzeCurrentVideo() {
    final DevAnalysisActions actions = ref.read(devAnalysisActionsProvider);
    if (!actions.canReanalyzeCurrentVideo) {
      return _showMessage('편집 중인 저장된 샷이 없어요');
    }
    actions.reanalyzeCurrentVideo();
    _showMessage('현재 영상을 다시 분석해요');
  }

  @override
  Widget build(BuildContext context) {
    final bool isDebugModeEnabled = ref.watch(isDebugModeEnabledProvider);
    final String? lastAnalysisSummary = readLastAnalysisSummary();
    final AnalysisJudgement? editorJudgement = ref
        .watch(editorAnalysisJudgementProvider)
        .value;
    final String? editorJudgementSummary = editorJudgement == null
        ? null
        : AnalysisJudgementFormatter.toSummaryLines(editorJudgement).join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DevToolsSection(
          title: '영상 위 표시',
          children: <Widget>[
            DevToggleRow(
              label: '분석 판단값 표시',
              isOn: isDebugModeEnabled,
              onChanged: (bool isOn) => ref
                  .read(debugModeProvider.notifier)
                  .setEnabled(isEnabled: isOn),
            ),
          ],
        ),
        DevToolsMessageLine(message: _message),
        DevToolsSection(
          title: '마지막 분석 판단값',
          children: <Widget>[
            DevTextBlock(
              text: lastAnalysisSummary,
              emptyText: '아직 분석한 영상이 없어요',
            ),
            BsPillButton(
              label: '판단값 복사',
              icon: Icons.copy_rounded,
              isExpanded: true,
              onPressed: () => _copyAnalysisSummary(lastAnalysisSummary),
            ),
          ],
        ),
        DevToolsSection(
          title: '편집 중인 영상 판단값',
          children: <Widget>[
            DevTextBlock(
              text: editorJudgementSummary,
              emptyText: '편집 중인 영상의 분석 기록이 없어요',
            ),
            BsPillButton(
              label: '편집 중인 영상 판단값 복사',
              icon: Icons.copy_rounded,
              isExpanded: true,
              onPressed: () => _copyAnalysisSummary(editorJudgementSummary),
            ),
          ],
        ),
        const DevInferenceAcceleratorSection(),
        DevToolsSection(
          title: '분석 실행',
          children: <Widget>[
            BsPillButton(
              label: '현재 영상 다시 분석',
              icon: Icons.replay_rounded,
              isExpanded: true,
              onPressed: _reanalyzeCurrentVideo,
            ),
            BsPillButton(
              label: '진단 JSON 공유하기',
              icon: Icons.ios_share_rounded,
              isExpanded: true,
              onPressed: _shareDiagnosticJson,
            ),
          ],
        ),
      ],
    );
  }
}
