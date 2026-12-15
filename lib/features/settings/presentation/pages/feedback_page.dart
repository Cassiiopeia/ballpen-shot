import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/app_brand.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';
import 'package:ballpen_shot/features/settings/application/feedback_message_builder.dart';
import 'package:ballpen_shot/features/settings/application/feedback_submitter.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/feedback_diagnostics_preview.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/feedback_message_field.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/feedback_diagnostics_toggle.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_screen_scaffold.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 의견 보내기 화면: 공 캐릭터 + 의견 입력 + "진단 정보와 함께 보내기"(기본 켜짐) + 보낼 내용(접힘) + 메일 보내기·복사
/// 메일 앱이 없거나 수신 주소가 없으면 같은 본문을 복사
class FeedbackPage extends ConsumerStatefulWidget {
  const FeedbackPage({super.key});

  @override
  ConsumerState<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends ConsumerState<FeedbackPage> {
  static const String _title = BsLabels.sendFeedback;
  static const String _sendLabel = '메일 보내기';
  static const String _copyLabel = '내용 복사';
  static const String _copiedMessage = '내용을 복사했어요.';
  static const String _copiedNoMailAppMessage = '메일 앱을 열 수 없어 내용을 복사했어요.';
  static const String _privacyNote =
      '영상 내용·사진·계정 정보는 보내지 않아요. 진단 정보에는 영상 파일 이름이 포함돼요.';

  final TextEditingController _messageController = TextEditingController();
  bool _shouldIncludeDiagnostics = true;
  String? _resultMessage;

  @override
  void initState() {
    super.initState();
    _messageController.addListener(() => setState(() => _resultMessage = null));
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  bool get _canSubmit => FeedbackMessageBuilder.canSubmit(
    userMessage: _messageController.text,
    shouldIncludeDiagnostics: _shouldIncludeDiagnostics,
  );

  /// 체크 상태에 따른 본문 (진단을 포함할 때만 수집 결과를 기다림)
  String? _buildBody(DiagnosticReport? report) {
    if (!_shouldIncludeDiagnostics) return _messageController.text.trim();
    if (report == null) return null;
    return FeedbackMessageBuilder.buildBody(
      userMessage: _messageController.text,
      shouldIncludeDiagnostics: _shouldIncludeDiagnostics,
      report: report,
    );
  }

  Future<void> _onSendPressed(String body) async {
    final FeedbackSubmitOutcome outcome = await ref
        .read(feedbackSubmitterProvider)
        .sendByMail(subject: '[${AppBrand.displayName}] $_title', body: body);
    if (!mounted) return;
    setState(() {
      _resultMessage = switch (outcome) {
        FeedbackSubmitOutcome.mailOpened => null,
        FeedbackSubmitOutcome.copiedNoRecipient => _copiedMessage,
        FeedbackSubmitOutcome.copiedMailUnavailable => _copiedNoMailAppMessage,
      };
    });
  }

  Future<void> _onCopyPressed(String body) async {
    await ref.read(feedbackSubmitterProvider).copyBody(body);
    if (!mounted) return;
    setState(() => _resultMessage = _copiedMessage);
  }

  /// 선택한 진단을 넣을 수 없는 동안에는 전송 버튼 옆에 이유 표시
  String? _statusMessage(AsyncValue<DiagnosticReport> diagnostics) {
    if (!_shouldIncludeDiagnostics || diagnostics.value != null) {
      return _resultMessage;
    }
    return diagnostics.hasError
        ? '진단 정보를 불러오지 못했어요. 진단을 끄면 글만 보낼 수 있어요.'
        : '진단 정보를 불러오고 있어요';
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<DiagnosticReport> diagnostics = ref.watch(
      diagnosticReportProvider,
    );
    final DiagnosticReport? report = diagnostics.value;
    final String? status = _statusMessage(diagnostics);
    final String? body = _buildBody(report);
    final bool canSubmit = _canSubmit && body != null;
    return SettingsScreenScaffold(
      title: _title,
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
        // 끌면 키보드 내림
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: <Widget>[
          const Center(
            child: BsIllustration(
              kind: BsIllustrationKind.analysisSearching,
              size: BsSizes.sheetIllustration,
            ),
          ),
          const SizedBox(height: BsSpacing.md),
          FeedbackMessageField(controller: _messageController),
          const SizedBox(height: BsSpacing.md),
          FeedbackDiagnosticsToggle(
            isChecked: _shouldIncludeDiagnostics,
            onChanged: (bool isChecked) => setState(() {
              _shouldIncludeDiagnostics = isChecked;
              _resultMessage = null;
            }),
          ),
          if (_shouldIncludeDiagnostics && report != null) ...<Widget>[
            const SizedBox(height: BsSpacing.md),
            FeedbackDiagnosticsPreview(previewText: report.toText()),
          ],
          const SizedBox(height: BsSpacing.md),
          Text(
            _shouldIncludeDiagnostics ? _privacyNote : '작성한 글만 보내요.',
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
          const SizedBox(height: BsSpacing.lg),
        ],
      ),
      bottomAction: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (status != null) ...<Widget>[
            Semantics(
              liveRegion: true,
              child: Text(
                status,
                textAlign: TextAlign.center,
                style: BsTypography.caption,
              ),
            ),
            const SizedBox(height: BsSpacing.sm),
          ],
          BsPillButton(
            label: _sendLabel,
            icon: Icons.send_rounded,
            isPrimary: true,
            isExpanded: true,
            onPressed: canSubmit ? () => _onSendPressed(body) : null,
          ),
          const SizedBox(height: BsSpacing.sm),
          BsPillButton(
            label: _copyLabel,
            icon: Icons.copy_rounded,
            isTextOnly: true,
            isExpanded: true,
            onPressed: canSubmit ? () => _onCopyPressed(body) : null,
          ),
        ],
      ),
    );
  }
}
