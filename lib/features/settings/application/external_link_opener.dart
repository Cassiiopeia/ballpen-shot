import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';

/// 바깥 브라우저로 주소 열기 > 열었는지
typedef ExternalLinkOpener = Future<bool> Function(Uri address);

final externalLinkOpenerProvider = Provider<ExternalLinkOpener>(
  (Ref ref) => (Uri address) async {
    try {
      return await launchUrl(address, mode: LaunchMode.externalApplication);
    } catch (error) {
      AppLogger.warning('external link', 'open failed', error: error);
      return false;
    }
  },
);
