import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 저장 멈춤 확인 (여러 개·한 개 공통): 멈추기 true, 계속 저장·저장이 먼저 끝남 false
Future<bool> confirmStopSaving(
  BuildContext context,
  WidgetRef ref, {
  required ProviderListenable<bool> isSaving,
  required String title,
  String? message,
}) async {
  final AppLocalizations texts = AppLocalizations.of(context);
  final ValueNotifier<bool> isObsolete = ValueNotifier<bool>(false);
  final ProviderSubscription<bool> subscription = ref.listenManual<bool>(
    isSaving,
    (_, bool isStillSaving) => isObsolete.value = !isStillSaving,
    fireImmediately: true,
  );
  try {
    return await showBsConfirmDialog(
      context: context,
      title: title,
      message: message,
      confirmLabel: texts.editorStopSaving,
      cancelLabel: texts.editorKeepSaving,
      isDestructive: true,
      isObsolete: isObsolete,
    );
  } finally {
    subscription.close();
    isObsolete.dispose();
  }
}
