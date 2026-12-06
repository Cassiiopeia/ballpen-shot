import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/presentation/design/components/bs_step_button.dart';

/// 프레임 이동 줄: -10 / -1 / +1 / +10 프레임 (재생·정지는 스크럽 줄)
class EditorPlaybackControls extends StatelessWidget {
  const EditorPlaybackControls({super.key, required this.playback});

  final EditorPlayback playback;

  // 프레임 이동 버튼: 이동 프레임 수 (음수: 이전)
  static const int _smallStepFrameCount = 1;
  static const int _largeStepFrameCount = 10;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        _buildStepButton(-_largeStepFrameCount),
        _buildStepButton(-_smallStepFrameCount),
        _buildStepButton(_smallStepFrameCount),
        _buildStepButton(_largeStepFrameCount),
      ],
    );
  }

  /// 프레임 수 > 버튼 (라벨 -10, +1, 접근성 이름 이전 10프레임, 다음 1프레임)
  Widget _buildStepButton(int frameCount) {
    final String direction = frameCount < 0 ? '이전' : '다음';
    return BsStepButton(
      label: frameCount < 0 ? '$frameCount' : '+$frameCount',
      semanticLabel: frameCount.abs() == _smallStepFrameCount
          ? '$direction 프레임'
          : '$direction ${frameCount.abs()}프레임',
      onPressed: () => playback.stepFrames(frameCount),
    );
  }
}
