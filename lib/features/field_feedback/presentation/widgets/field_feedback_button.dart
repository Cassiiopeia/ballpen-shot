import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_draft_notifier.dart';
import 'package:ballpen_shot/features/field_feedback/presentation/widgets/field_feedback_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';

/// 편집 화면 위 줄의 피드백 보내기 버튼 (테스트 빌드 전용): 누르면 이 영상의 피드백 시트
class FieldFeedbackButton extends ConsumerWidget {
  const FieldFeedbackButton({
    super.key,
    required this.videoPath,
    required this.readPlaybackPosition,
    required this.readEditorResult,
  });

  // 선이 그려지지 않은 원본 영상 파일
  final String videoPath;
  final Duration Function() readPlaybackPosition;
  final AutoTrackResult? Function() readEditorResult;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BsIconButton(
      icon: Icons.bug_report_outlined,
      semanticLabel: FieldFeedbackSheet.title,
      onPressed: () => showFieldFeedbackSheet(
        context,
        ref,
        videoPath: videoPath,
        playbackPosition: readPlaybackPosition(),
        readEditorResult: readEditorResult,
      ),
    );
  }
}

/// 피드백 시트 열기: 이 영상 초안 이어 쓰기(다른 영상·보낸 초안이면 새로)
Future<void> showFieldFeedbackSheet(
  BuildContext context,
  WidgetRef ref, {
  required String videoPath,
  required Duration playbackPosition,
  required AutoTrackResult? Function() readEditorResult,
}) {
  ref.read(fieldFeedbackDraftProvider.notifier).openFor(videoPath);
  return showBsBottomSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) => FieldFeedbackSheet(
      playbackPosition: playbackPosition,
      readEditorResult: readEditorResult,
    ),
  );
}
