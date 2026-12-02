import 'package:ballpen_shot/features/settings/application/diagnostic_report.dart';

/// 의견 본문 만들기: 사용자가 쓴 의견 + (체크 시) 구분선과 진단 정보
abstract final class FeedbackMessageBuilder {
  static const String diagnosticsDivider = '--- diagnostics ---';

  /// 진단 포함 꺼짐 > 의견만, 켜짐 > 의견 + 구분선 + 진단 (의견이 비어도 진단은 붙음)
  static String buildBody({
    required String userMessage,
    required bool shouldIncludeDiagnostics,
    required DiagnosticReport report,
  }) {
    final String trimmedMessage = userMessage.trim();
    if (!shouldIncludeDiagnostics) return trimmedMessage;
    final String diagnostics = '$diagnosticsDivider\n${report.toText()}';
    return trimmedMessage.isEmpty
        ? diagnostics
        : '$trimmedMessage\n\n$diagnostics';
  }

  /// 보낼 내용이 있는지: 의견이 있거나 진단을 포함할 때
  static bool canSubmit({
    required String userMessage,
    required bool shouldIncludeDiagnostics,
  }) => shouldIncludeDiagnostics || userMessage.trim().isNotEmpty;
}
