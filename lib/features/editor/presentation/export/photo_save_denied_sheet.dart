import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_permission_prompt_sheet.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 사진 저장 권한 없음 시트: [설정 열기] 시스템 설정, [공유하기] 공유 시트로 저장 (영상 저장 시트 위에 뜸)
abstract final class PhotoSaveDeniedSheet {
  static const String title = '갤러리에 저장하지 못했어요';

  static Future<void> show(BuildContext context, WidgetRef ref) {
    return showBsPermissionPromptSheet(
      context: context,
      illustration: BsIllustrationKind.photoSavePermission,
      title: title,
      message: EditorExportTexts.photoAccessOffMessage,
      primaryLabel: BsLabels.openSettings,
      onPrimaryPressed: () =>
          unawaited(ref.read(appSettingsOpenerProvider).open()),
      secondaryLabel: BsLabels.share,
      onSecondaryPressed: () =>
          unawaited(ref.read(videoExportProvider.notifier).share()),
    );
  }
}
