import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/point_navigation.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 영상 위 상태 알림: 점 편집 중 '점 4 / 8 · 정점', 재생 중 '재생 중', 후보 장면이 있으면 '후보 장면 2곳'
/// 상태가 바뀌면 페이드 (우선순위: 점 편집 > 재생 중 > 후보 장면)
class EditorStatusBadge extends ConsumerWidget {
  const EditorStatusBadge({super.key, required this.playback});

  final EditorPlayback playback;

  static const String _playingLabel = '재생 중';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorState editorState = ref.watch(editorProvider);
    final int possibleCount = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) => state.possibleShots.length,
      ),
    );
    return ValueListenableBuilder<bool>(
      valueListenable: playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        final String? label = _toLabel(editorState, isPlaying, possibleCount);
        return IgnorePointer(
          child: AnimatedSwitcher(
            duration: BsMotion.resolve(context, BsMotion.slow),
            switchInCurve: BsMotion.curve,
            switchOutCurve: BsMotion.curve,
            child: label == null ? const SizedBox.shrink() : _buildBadge(label),
          ),
        );
      },
    );
  }

  /// 검정 반투명 알약 한 개 (문구가 바뀌면 key로 페이드 교체)
  Widget _buildBadge(String label) {
    return BsPanel(
      key: ValueKey<String>(label),
      style: BsSurfaceStyle.videoOverlay,
      radius: BsRadius.pill,
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.lg,
        vertical: BsSpacing.sm,
      ),
      child: Text(label, maxLines: 1, style: BsTypography.label),
    );
  }

  /// 상태 > 알림 문구 (표시할 것이 없으면 null)
  String? _toLabel(EditorState editorState, bool isPlaying, int possibleCount) {
    final int? pointIndex = editorState.selectedPointIndex;
    if (pointIndex != null && pointIndex < editorState.points.length) {
      final String? role = PointNavigation.toRoleLabel(
        editorState.points,
        pointIndex,
      );
      final String position =
          '점 ${pointIndex + 1} / ${editorState.points.length}';
      return role == null ? position : '$position · $role';
    }
    if (isPlaying) return _playingLabel;
    return possibleCount > 0 ? '후보 장면 $possibleCount곳' : null;
  }
}
