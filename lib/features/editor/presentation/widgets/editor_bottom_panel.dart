import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_dock.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_timeline_bar.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 아래 유리 판 (영상 아래 자리, 영상을 덮지 않음): 타임라인(항상) > 옵션 시트(탭 눌렀을 때만) > 도크(항상)
class EditorBottomPanel extends StatelessWidget {
  const EditorBottomPanel({
    super.key,
    required this.playback,
    required this.canSaveDefaultStyle,
  });

  final EditorPlayback playback;
  // false: 저장 불가 (웹) > 기본값 버튼 숨김
  final bool canSaveDefaultStyle;

  @override
  Widget build(BuildContext context) {
    return BsGlassPanel(
      canUseBlur: !_isLowMemoryDevice(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: BsSpacing.xs),
            child: EditorTimelineBar(playback: playback),
          ),
          EditorOptionSheet(
            playback: playback,
            canSaveDefaultStyle: canSaveDefaultStyle,
          ),
          Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom,
            ),
            child: const EditorDock(),
          ),
        ],
      ),
    );
  }

  /// 메모리 낮은 기기: 메모리 예산 등급 low (분석 시작·메모리 경고 때 바뀜, 다음 다시 그릴 때 반영) > 흐림 대신 불투명 판
  static bool _isLowMemoryDevice() =>
      MemoryBudgetController.shared.currentTier == MemoryBudgetTier.low;
}
