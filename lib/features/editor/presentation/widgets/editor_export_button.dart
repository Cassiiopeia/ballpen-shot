import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 영상 저장 버튼(위 줄 주 버튼): 저장 옵션 시트 열기 (궤적이 있고 만드는 중이 아닐 때만 켜짐)
class EditorExportButton extends ConsumerWidget {
  const EditorExportButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  static const String exportLabel = BsLabels.saveVideo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool hasAnyPoint = ref.watch(
      editorProvider.select((EditorState state) => state.hasAnyPoint),
    );
    final bool isExporting = ref.watch(
      videoExportProvider.select((VideoExportState state) => state.isRunning),
    );
    return BsPillButton(
      label: exportLabel,
      icon: Icons.download_rounded,
      isCompact: true,
      isPrimary: true,
      onPressed: hasAnyPoint && !isExporting ? onPressed : null,
    );
  }
}
