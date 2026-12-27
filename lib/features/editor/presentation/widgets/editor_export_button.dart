import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상 저장 버튼(위 줄 주 버튼): 저장 옵션 시트 열기 (궤적이 있고 만드는 중이 아닐 때만 켜짐)
class EditorExportButton extends ConsumerWidget {
  const EditorExportButton({
    super.key,
    required this.onPressed,
    this.isIconOnly = false,
  });

  final VoidCallback onPressed;
  // 위 줄 폭이 모자람: 다른 버튼을 줄이지 않고 글자를 뺌
  final bool isIconOnly;

  /// 글자까지 둔 버튼의 누름 폭 (위 줄에 들어가는지 판단용)
  static double measureLabeledWidth(BuildContext context) => math.max(
    BsSizes.touchTarget,
    _buildButton(context, onPressed: null).measureWidth(context),
  );

  static BsPillButton _buildButton(
    BuildContext context, {
    required VoidCallback? onPressed,
    bool isIconOnly = false,
  }) => BsPillButton(
    label: AppLocalizations.of(context).commonSaveVideo,
    icon: Icons.download_rounded,
    isCompact: true,
    isPrimary: true,
    isIconOnly: isIconOnly,
    onPressed: onPressed,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool hasAnyPoint = ref.watch(
      editorProvider.select((EditorState state) => state.hasAnyPoint),
    );
    final bool isExporting = ref.watch(
      videoExportProvider.select((VideoExportState state) => state.isRunning),
    );
    return _buildButton(
      context,
      isIconOnly: isIconOnly,
      onPressed: hasAnyPoint && !isExporting ? onPressed : null,
    );
  }
}
