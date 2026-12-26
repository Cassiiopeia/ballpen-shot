import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/components/bs_notice_toast.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

// 결과 알림이 보이는 시간
const Duration _noticeDuration = Duration(seconds: 4);

/// 저장 시트를 먼저 닫은 갤러리 저장의 결과 알림: 담기가 끝나면 지금 화면 위에 한 줄
Future<void> showDetachedSaveNotice(
  BuildContext context,
  Future<VideoExportDeliveryNotice> pendingSave, {
  int unsavedCount = 0,
}) async {
  // 시트를 연 화면이 사라져도 남도록 최상위 겹침과 문구를 미리 잡음
  final OverlayState overlay = Overlay.of(context, rootOverlay: true);
  final AppLocalizations texts = AppLocalizations.of(context);
  final VideoExportDeliveryNotice notice = await pendingSave;
  if (!overlay.mounted || notice == VideoExportDeliveryNotice.none) return;
  final String resultText = notice == VideoExportDeliveryNotice.savedToGallery
      ? texts.editorSavedToGallery
      : EditorExportTexts.deliveryNoticeOf(texts, notice);
  final String message = unsavedCount > 0
      ? '$resultText\n${texts.editorBatchNotSaved(unsavedCount)}'
      : resultText;
  final OverlayEntry entry = OverlayEntry(
    builder: (BuildContext overlayContext) => Positioned(
      left: BsSpacing.screenEdge,
      right: BsSpacing.screenEdge,
      bottom:
          MediaQuery.paddingOf(overlayContext).bottom +
          BsSizes.floatingBarHeight,
      child: IgnorePointer(
        child: Center(
          child: Semantics(
            liveRegion: true,
            child: BsNoticeToast(message: message, isMultilineExpected: true),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  Timer(_noticeDuration, () {
    entry.remove();
    entry.dispose();
  });
}
