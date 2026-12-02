import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 영상 탭: 좌우 반전·전체 궤적(끔·켬), 궤적 추가·삭제·자동 분석, 영상 저장(주 버튼)
/// 궤적 삭제는 선택한 타구가 있을 때, 자동 분석은 분석할 영상이 있을 때, 영상 저장은 저장 가능할 때만 표시
class VideoOptionPanel extends ConsumerWidget {
  const VideoOptionPanel({super.key, this.onExportPressed});

  // null: 영상 저장 불가 (웹, 영상 파일 경로 없음) > 영상 저장 버튼 숨김
  final VoidCallback? onExportPressed;

  static const String _mirrorLabel = '좌우 반전';
  static const String _fullPathLabel = '전체 궤적';
  static const String _addFlightLabel = '궤적 추가';
  static const String _removeFlightLabel = '궤적 삭제';
  static const String _reanalyzeLabel = '자동 분석';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VoidCallback? onExportPressed = this.onExportPressed;
    return EditorOptionPanelScroll(
      children: <Widget>[
        EditorOptionPair(
          first: _buildMirrorField(ref),
          second: _buildFullPathField(ref),
        ),
        _buildFlightButtons(ref),
        if (onExportPressed != null)
          EditorExportButton(onPressed: onExportPressed),
      ],
    );
  }

  Widget _buildMirrorField(WidgetRef ref) {
    final bool isMirrored = ref.watch(
      editorProvider.select((EditorState state) => state.isMirrored),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return EditorOptionField(
      label: _mirrorLabel,
      child: BsSegmentedControl<bool>(
        options: EditorStyleOptionField.toggleOptions(),
        selectedValue: isMirrored,
        onChanged: (bool isEnabled) {
          if (isEnabled != isMirrored) editorNotifier.toggleMirror();
        },
      ),
    );
  }

  Widget _buildFullPathField(WidgetRef ref) {
    final bool isFullPathVisible = ref.watch(
      editorProvider.select((EditorState state) => state.isFullPathVisible),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return EditorOptionField(
      label: _fullPathLabel,
      child: BsSegmentedControl<bool>(
        options: EditorStyleOptionField.toggleOptions(),
        selectedValue: isFullPathVisible,
        onChanged: (bool isEnabled) {
          if (isEnabled != isFullPathVisible) editorNotifier.toggleFullPath();
        },
      ),
    );
  }

  /// 궤적 추가 · 궤적 삭제(선택한 타구가 있을 때) · 자동 분석(분석 가능할 때)
  Widget _buildFlightButtons(WidgetRef ref) {
    final bool hasSelectedFlight = ref.watch(
      editorProvider.select(
        (EditorState state) => state.selectedFlight != null,
      ),
    );
    final bool canAnalyze = ref.watch(
      autoTrackProvider.select((AutoTrackState state) => state.canAnalyze),
    );
    final bool isAnalyzing = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) => state.status == AutoTrackStatus.analyzing,
      ),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return Wrap(
      spacing: BsSpacing.sm,
      runSpacing: BsSpacing.sm,
      children: <Widget>[
        BsPillButton(
          label: _addFlightLabel,
          icon: Icons.add_rounded,
          isCompact: true,
          onPressed: editorNotifier.addEmptyFlight,
        ),
        if (hasSelectedFlight)
          BsPillButton(
            label: _removeFlightLabel,
            isCompact: true,
            isDestructive: true,
            onPressed: editorNotifier.removeSelectedFlight,
          ),
        if (canAnalyze)
          BsPillButton(
            label: _reanalyzeLabel,
            isCompact: true,
            // 분석 중에는 누를 수 없음
            onPressed: isAnalyzing
                ? null
                : ref.read(autoTrackProvider.notifier).restart,
          ),
      ],
    );
  }
}
