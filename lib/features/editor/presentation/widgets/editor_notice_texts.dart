import 'package:ballpen_shot/core/format/korean_object_particle.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 편집 알림 종류·수 > 화면 언어의 문장
abstract final class EditorNoticeTexts {
  static String format(AppLocalizations texts, EditorNoticeMessage message) {
    final int number = message.number ?? 0;
    // 조사(을/를)는 한국어 문장에만 쓰임
    final String particle = KoreanObjectParticle.afterNumber(number);
    return switch (message.kind) {
      EditorNoticeKind.flightRemoved =>
        message.number == null
            ? texts.editorShotDeleted
            : texts.editorShotNumberDeleted(number, particle),
      EditorNoticeKind.predictionRemoved => texts.editorPredictionDeleted,
      EditorNoticeKind.pointRemoved => texts.editorPointNumberDeleted(
        number,
        particle,
      ),
      EditorNoticeKind.autoResultRestored => texts.editorAutoRestored,
      EditorNoticeKind.flightsCut => texts.editorShotsPartlyCut(number),
      EditorNoticeKind.speedChangesWithSpacing => texts.editorSpacingSpeedHint,
      EditorNoticeKind.longPressToAddPoint => texts.editorLongPressAddHint,
      EditorNoticeKind.pauseToEditPoints => texts.editorPauseToEditHint,
      EditorNoticeKind.showLineToEditPoints => texts.editorShowLineToEditHint,
    };
  }
}
