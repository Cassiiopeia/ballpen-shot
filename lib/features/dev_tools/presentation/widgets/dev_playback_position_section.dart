import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_section.dart';
import 'package:ballpen_shot/features/editor/application/active_editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 재생 위치 지정: 열린 편집 화면 영상을 정한 시각으로 바로 이동 (E2E 캡처·판정 시각 고정용)
/// 버튼 이름은 "0:02" 형식 (분석 결과 강제의 "2초"와 Semantics 이름이 겹치지 않음)
class DevPlaybackPositionSection extends ConsumerWidget {
  const DevPlaybackPositionSection({super.key, required this.onMessage});

  // 이동 결과 안내 한 줄 (탭의 안내 줄에 표시)
  final ValueChanged<String> onMessage;

  // 이동 시각(초): 0 처음 + 분석 결과 강제의 첫 타구 시각 선택지(2·5·8)
  static const List<int> _targetSecondChoices = <int>[0, 2, 5, 8];

  /// 편집 화면 재생 조작 확인 > 이동 > 실제 도착 시각 안내 (편집 화면이 없으면 안내만)
  Future<void> _seekTo(WidgetRef ref, Duration target) async {
    final EditorPlayback? playback = ref
        .read(activeEditorPlaybackProvider)
        .current;
    if (playback == null) return onMessage('편집 화면이 열려 있지 않아요');
    await playback.seekTo(target);
    final String arrivedTime = PlaybackTimeFormatter.format(
      playback.position.value,
    );
    AppLogger.info('dev e2e', 'playback seeked : position=$arrivedTime');
    onMessage('$arrivedTime 위치로 옮겼어요');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DevToolsSection(
      title: '재생 위치',
      children: <Widget>[
        Row(
          children: <Widget>[
            for (final int seconds in _targetSecondChoices) ...<Widget>[
              if (seconds != _targetSecondChoices.first)
                const SizedBox(width: BsSpacing.sm),
              Expanded(child: _buildSeekButton(ref, seconds)),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildSeekButton(WidgetRef ref, int seconds) {
    final Duration target = Duration(seconds: seconds);
    return BsPillButton(
      label: PlaybackTimeFormatter.formatWholeSeconds(target),
      isCompact: true,
      isDense: true,
      isExpanded: true,
      onPressed: () => _seekTo(ref, target),
    );
  }
}
