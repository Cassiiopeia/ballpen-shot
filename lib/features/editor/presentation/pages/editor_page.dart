import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/video_editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_screen_layout.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 편집 화면: 영상 위 궤적 편집, 컨트롤러·시계 소유와 정리
class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key, required this.controller});

  // initialize가 끝난 컨트롤러 (이 화면이 dispose)
  final VideoPlayerController controller;

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage>
    with SingleTickerProviderStateMixin {
  static const String _closeConfirmTitle = '편집을 닫을까요?';
  static const String _closeConfirmLabel = '닫기';
  static const String _keepEditingLabel = '계속 편집';

  late final VideoEditorPlayback _playback;

  @override
  void initState() {
    super.initState();
    _playback = VideoEditorPlayback(
      controller: widget.controller,
      tickerProvider: this,
    );
  }

  @override
  void dispose() {
    _playback.dispose();
    widget.controller.dispose();
    super.dispose();
  }

  /// 닫기: 찍은 점이 있으면 확인 후 닫음
  Future<void> _onClosePressed() async {
    final bool hasPoints = ref.read(editorProvider).points.isNotEmpty;
    if (hasPoints) {
      final bool isCloseConfirmed = await showBsConfirmDialog(
        context: context,
        title: _closeConfirmTitle,
        confirmLabel: _closeConfirmLabel,
        cancelLabel: _keepEditingLabel,
      );
      if (!isCloseConfirmed || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<double>(
      editorProvider.select((EditorState state) => state.playbackSpeed),
      (_, double playbackSpeed) => _playback.setPlaybackSpeed(playbackSpeed),
    );
    final bool hasPoints = ref.watch(
      editorProvider.select((EditorState state) => state.points.isNotEmpty),
    );
    return PopScope(
      canPop: !hasPoints,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) _onClosePressed();
      },
      child: Scaffold(
        backgroundColor: BsColors.background,
        body: EditorScreenLayout(
          playback: _playback,
          video: VideoPlayer(widget.controller),
          videoAspectRatio: widget.controller.value.aspectRatio,
          onClosePressed: _onClosePressed,
        ),
      ),
    );
  }
}
