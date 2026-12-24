import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_trim_editing.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_analysis_indicator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_control_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trim_controls.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_dock.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_timeline_bar.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 아래 유리 판 (영상 아래 자리, 영상을 덮지 않음): 조작 줄 > 타임라인 > 옵션 시트(탭 눌렀을 때만) > 도크
/// 자르기 편집 중에는 자르기 판만 보임
class EditorBottomPanel extends ConsumerWidget {
  const EditorBottomPanel({
    super.key,
    required this.playback,
    required this.canSaveDefaultStyle,
  });

  final EditorPlayback playback;
  // false: 저장 불가 (웹) > 기본값 버튼 숨김
  final bool canSaveDefaultStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isTrimming = ref.watch(editorTrimModeProvider).isEditing;
    final double safeBottom = MediaQuery.paddingOf(context).bottom;
    return BsGlassPanel(
      canUseBlur: !_isLowMemoryDevice(),
      // 판 높이가 부드럽게 바뀌고 새 내용이 나타남
      child: BsAnimatedSize(
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (isTrimming)
              BsRiseIn(
                child: Padding(
                  padding: EdgeInsets.only(bottom: safeBottom),
                  child: EditorTrimPanel(playback: playback),
                ),
              ),
            // 지우지 않고 숨김: 지우면 분석 탭이 보던 상태가 버려짐
            Visibility(
              visible: !isTrimming,
              maintainState: true,
              child: AnimatedOpacity(
                opacity: isTrimming ? 0 : 1,
                duration: BsMotion.resolve(context, BsMotion.slow),
                child: _buildEditingControls(safeBottom),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 조작 줄 > 타임라인 > 옵션 시트 > 분석 진행 > 도크
  Widget _buildEditingControls(double safeBottom) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: BsSpacing.xs),
          child: EditorControlRow(playback: playback),
        ),
        EditorTimelineBar(playback: playback),
        EditorOptionSheet(
          playback: playback,
          canSaveDefaultStyle: canSaveDefaultStyle,
        ),
        // 분석 진행: 영상을 가리지 않게 판 안에
        const EditorAnalysisIndicator(),
        Padding(
          padding: EdgeInsets.only(bottom: safeBottom),
          child: const EditorDock(),
        ),
      ],
    );
  }

  /// 메모리 낮은 기기: 메모리 예산 등급 low (분석 시작·메모리 경고 때 바뀜, 다음 다시 그릴 때 반영) > 흐림 대신 불투명 판
  static bool _isLowMemoryDevice() =>
      MemoryBudgetController.shared.currentTier == MemoryBudgetTier.low;
}
