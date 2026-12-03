import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ballpen_shot/core/app_config.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';

/// 보내기 결과: mailOpened 메일 작성 화면 열림, copiedNoRecipient 수신 주소가 없어 복사, copiedMailUnavailable 메일 앱이 없어 복사
enum FeedbackSubmitOutcome {
  mailOpened,
  copiedNoRecipient,
  copiedMailUnavailable,
}

/// 메일 작성 화면 열기 (열렸으면 true)
typedef MailComposeLauncher = Future<bool> Function(Uri mailUri);

/// 클립보드 복사
typedef ClipboardWriter = Future<void> Function(String text);

/// 의견 보내기: 메일 작성 화면 열기, 열 수 없으면 같은 본문을 복사
class FeedbackSubmitter {
  const FeedbackSubmitter({
    required this.recipient,
    required this.launchMailCompose,
    required this.writeClipboard,
  });

  final String recipient;
  final MailComposeLauncher launchMailCompose;
  final ClipboardWriter writeClipboard;

  static const String logTag = 'feedback send';

  /// 수신 주소 없음 > 복사, 있음 > 메일 열기 (실패·예외 시 복사)
  Future<FeedbackSubmitOutcome> sendByMail({
    required String subject,
    required String body,
  }) async {
    if (recipient.isEmpty) {
      await writeClipboard(body);
      AppLogger.info(logTag, 'no recipient configured, copied');
      return FeedbackSubmitOutcome.copiedNoRecipient;
    }
    final Uri mailUri = buildMailUri(
      recipient: recipient,
      subject: subject,
      body: body,
    );
    bool isMailOpened = false;
    try {
      isMailOpened = await launchMailCompose(mailUri);
    } catch (error) {
      AppLogger.warning(
        logTag,
        'mail launch threw : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
    if (isMailOpened) {
      AppLogger.info(logTag, 'mail compose opened : bodyLength=${body.length}');
      return FeedbackSubmitOutcome.mailOpened;
    }
    await writeClipboard(body);
    AppLogger.warning(logTag, 'mail app unavailable, copied');
    return FeedbackSubmitOutcome.copiedMailUnavailable;
  }

  /// 본문 복사
  Future<void> copyBody(String body) async {
    await writeClipboard(body);
    AppLogger.info(logTag, 'copied : bodyLength=${body.length}');
  }

  /// mailto 주소: 제목·본문은 퍼센트 인코딩 (공백이 +로 보이지 않게 직접 조립)
  static Uri buildMailUri({
    required String recipient,
    required String subject,
    required String body,
  }) {
    return Uri(
      scheme: 'mailto',
      path: recipient,
      query:
          'subject=${Uri.encodeComponent(subject)}'
          '&body=${Uri.encodeComponent(body)}',
    );
  }
}

final feedbackSubmitterProvider = Provider<FeedbackSubmitter>((Ref ref) {
  return FeedbackSubmitter(
    recipient: AppConfig.feedbackEmail,
    launchMailCompose: launchUrl,
    writeClipboard: (String text) =>
        Clipboard.setData(ClipboardData(text: text)),
  );
});
