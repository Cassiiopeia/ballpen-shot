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
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 의견 보내기 화면: 공 캐릭터 + 의견 입력 + "진단 정보와 함께 보내기"(기본 켜짐) + 보낼 내용(접힘) + 메일 보내기·복사
/// 메일 앱이 없거나 수신 주소가 없으면 같은 본문을 복사
class FeedbackPage extends ConsumerStatefulWidget {
  const FeedbackPage({super.key});

  @override
  ConsumerState<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends ConsumerState<FeedbackPage> {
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
    final AppLocalizations texts = AppLocalizations.of(context);
    final FeedbackSubmitOutcome outcome = await ref
        .read(feedbackSubmitterProvider)
        .sendByMail(
          subject: '[${AppBrand.displayName}] ${texts.commonSendFeedback}',
          body: body,
        );
    if (!mounted) return;
    setState(() {
      _resultMessage = switch (outcome) {
        FeedbackSubmitOutcome.mailOpened => null,
        FeedbackSubmitOutcome.copiedNoRecipient => texts.feedbackCopied,
        FeedbackSubmitOutcome.copiedMailUnavailable =>
          texts.feedbackCopiedNoMailApp,
      };
    });
  }

  Future<void> _onCopyPressed(String body) async {
    await ref.read(feedbackSubmitterProvider).copyBody(body);
    if (!mounted) return;
    final String message = AppLocalizations.of(context).feedbackCopied;
    setState(() => _resultMessage = message);
  }

  /// 선택한 진단을 넣을 수 없는 동안에는 전송 버튼 옆에 이유 표시
  String? _statusMessage(AsyncValue<DiagnosticReport> diagnostics) {
    if (!_shouldIncludeDiagnostics || diagnostics.value != null) {
      return _resultMessage;
    }
    return diagnostics.hasError
        ? AppLocalizations.of(context).feedbackDiagnosticsFailed
        : AppLocalizations.of(context).feedbackDiagnosticsLoading;
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final AsyncValue<DiagnosticReport> diagnostics = ref.watch(
      diagnosticReportProvider,
    );
    final DiagnosticReport? report = diagnostics.value;
    final String? status = _statusMessage(diagnostics);
    final String? body = _buildBody(report);
    final bool canSubmit = _canSubmit && body != null;
    return SettingsScreenScaffold(
      title: texts.commonSendFeedback,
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
            _shouldIncludeDiagnostics
                ? texts.feedbackPrivacyNote
                : texts.feedbackMessageOnly,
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
            label: texts.feedbackSendMail,
            icon: Icons.send_rounded,
            isPrimary: true,
            isExpanded: true,
            onPressed: canSubmit ? () => _onSendPressed(body) : null,
          ),
          const SizedBox(height: BsSpacing.sm),
          BsPillButton(
            label: texts.feedbackCopy,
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
