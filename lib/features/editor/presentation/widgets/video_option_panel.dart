import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';

/// 영상 탭: 좌우 반전·전체 궤적(끔·켬), 자동 분석, 영상 저장(주 버튼)
/// 자동 분석은 분석할 영상이 있을 때, 영상 저장은 저장 가능할 때만 표시
class VideoOptionPanel extends ConsumerWidget {
  const VideoOptionPanel({super.key, this.onExportPressed});

  // null: 영상 저장 불가 (웹, 영상 파일 경로 없음) > 영상 저장 버튼 숨김
  final VoidCallback? onExportPressed;

  static const String _mirrorLabel = '좌우 반전';
  static const String _fullPathLabel = '전체 궤적';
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
        if (ref.watch(
          autoTrackProvider.select((AutoTrackState state) => state.canAnalyze),
        ))
          _buildAnalyzeButton(ref),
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

  /// 자동 분석: 화면 밖 분석 연결이 있으면 대기열에서, 없으면 편집기 안에서 (대기·분석 중에는 누를 수 없음)
  Widget _buildAnalyzeButton(WidgetRef ref) {
    final EditorAnalysisLink? analysisLink = ref.watch(
      editorSessionProvider.select(
        (EditorSession session) => session.analysisLink,
      ),
    );
    final bool isAnalyzing = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) => state.status == AutoTrackStatus.analyzing,
      ),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: BsPillButton(
        label: _reanalyzeLabel,
        isCompact: true,
        onPressed: isAnalyzing
            ? null
            : analysisLink?.restartAnalysis ??
                  ref.read(autoTrackProvider.notifier).restart,
      ),
    );
  }
}
