import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_candidate_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_situation.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/point_navigation.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 재생 탭 아래 한 줄: 지금 할 수 있는 일만 보여 주고 주 버튼은 하나
/// 상황 4가지: 궤적 없음(점 찍기), 궤적 선택(임팩트로 이동·점 편집·삭제), 점 편집 중(이전 점·다음 점·점 삭제), 후보 선택(궤적 만들기)
/// 상황이 바뀌면 버튼이 아래에서 올라오며 순서대로 등장
class EditorContextRow extends ConsumerWidget {
  const EditorContextRow({super.key, required this.playback});

  final EditorPlayback playback;

  static const String _noTrajectoryHint = '공이 맞는 장면에서 멈추고\n점을 찍어 궤적을 만들어요';
  static const String _playingHint = '멈추면 점을 찍을 수 있어요';
  static const String _candidateHint = '이 장면에서 공이 출발한 것 같아요';
  static const String addPointLabel = '점 찍기';
  static const String moveToImpactLabel = '임팩트로 이동';
  static const String editPointLabel = '점 편집';
  static const String removeFlightLabel = '삭제';
  static const String previousPointLabel = '이전 점';
  static const String nextPointLabel = '다음 점';
  static const String removePointLabel = '점 삭제';
  static const String finishPointEditLabel = '점 편집 끝';
  static const String createFlightLabel = '궤적 만들기';

  // 영상 정중앙 (점 찍기 버튼이 처음 놓는 위치, 놓은 뒤 손잡이로 옮김)
  static const Offset _videoCenter = Offset(0.5, 0.5);
  static const int _previousStep = -1;
  static const int _nextStep = 1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorState editorState = ref.watch(editorProvider);
    final AutoTrackState autoTrackState = ref.watch(autoTrackProvider);
    final EditorSituation situation = resolveEditorSituation(
      editorState: editorState,
      autoTrackState: autoTrackState,
    );
    return SizedBox(
      height: BsSizes.touchTarget,
      child: AnimatedSwitcher(
        duration: BsMotion.resolve(context, BsMotion.fast),
        child: KeyedSubtree(
          key: ValueKey<EditorSituation>(situation),
          child: _buildRow(ref, situation, editorState, autoTrackState),
        ),
      ),
    );
  }

  Widget _buildRow(
    WidgetRef ref,
    EditorSituation situation,
    EditorState editorState,
    AutoTrackState autoTrackState,
  ) {
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return switch (situation) {
      EditorSituation.noTrajectory => _buildNoTrajectoryRow(editorNotifier),
      EditorSituation.trajectorySelected => _buildTrajectorySelectedRow(
        editorNotifier,
        editorState,
      ),
      EditorSituation.editingPoint => _buildEditingPointRow(
        editorNotifier,
        editorState,
      ),
      EditorSituation.candidateSelected => _buildCandidateRow(
        editorNotifier,
        ref.read(autoTrackProvider.notifier),
        autoTrackState,
      ),
    };
  }

  /// 안내 문구 > 점 찍기 (재생 중에는 문구만)
  Widget _buildNoTrajectoryRow(EditorNotifier editorNotifier) {
    return ValueListenableBuilder<bool>(
      valueListenable: playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        return _buildLine(<Widget>[
          _buildHint(isPlaying ? _playingHint : _noTrajectoryHint),
          if (!isPlaying)
            BsPillButton(
              label: addPointLabel,
              isCompact: true,
              isPrimary: true,
              onPressed: () => editorNotifier.addOrReplacePoint(
                playback.position.value,
                _videoCenter,
              ),
            ),
        ]);
      },
    );
  }

  /// 임팩트로 이동, 점 편집 > (빈 공간) > 삭제
  Widget _buildTrajectorySelectedRow(
    EditorNotifier editorNotifier,
    EditorState editorState,
  ) {
    final BallFlight? selectedFlight = editorState.selectedFlight;
    return _buildLine(<Widget>[
      _buildButton(moveToImpactLabel, () {
        final Duration? impactTime = selectedFlight?.markerTime;
        if (impactTime != null) playback.seekTo(impactTime);
      }),
      _buildButton(
        editPointLabel,
        () => _startPointEdit(editorNotifier, editorState.points),
      ),
      const Spacer(),
      _buildButton(
        removeFlightLabel,
        editorNotifier.removeSelectedFlight,
        isDestructive: true,
      ),
    ]);
  }

  /// 이전 점, 다음 점, 닫기(X) > (빈 공간) > 점 삭제(주 버튼)
  Widget _buildEditingPointRow(
    EditorNotifier editorNotifier,
    EditorState editorState,
  ) {
    final int? selectedPointIndex = editorState.selectedPointIndex;
    if (selectedPointIndex == null) return const SizedBox.shrink();
    return _buildLine(<Widget>[
      _buildButton(
        previousPointLabel,
        () => _selectPointByStep(editorNotifier, editorState, _previousStep),
      ),
      _buildButton(
        nextPointLabel,
        () => _selectPointByStep(editorNotifier, editorState, _nextStep),
      ),
      BsIconButton(
        icon: Icons.close_rounded,
        semanticLabel: finishPointEditLabel,
        hasBackground: false,
        onPressed: () => editorNotifier.selectPoint(null),
      ),
      const Spacer(),
      _buildButton(
        removePointLabel,
        () => editorNotifier.removePoint(selectedPointIndex),
        isPrimary: true,
      ),
    ]);
  }

  /// 안내 문구 > 취소, 궤적 만들기(주 버튼)
  Widget _buildCandidateRow(
    EditorNotifier editorNotifier,
    AutoTrackNotifier autoTrackNotifier,
    AutoTrackState autoTrackState,
  ) {
    return _buildLine(<Widget>[
      _buildHint(_candidateHint),
      _buildButton(
        BsLabels.cancel,
        () => autoTrackNotifier.selectPossible(null),
        isTextOnly: true,
      ),
      _buildButton(
        createFlightLabel,
        () => createFlightFromPossible(
          editorNotifier: editorNotifier,
          autoTrackNotifier: autoTrackNotifier,
          possible: autoTrackState.selectedPossible,
        ),
        isPrimary: true,
      ),
    ]);
  }

  /// 가장 가까운 점을 선택하고 그 시각으로 이동
  void _startPointEdit(
    EditorNotifier editorNotifier,
    List<TrajectoryPoint> points,
  ) {
    final int? nearestIndex = PointNavigation.findNearestPointIndex(
      points,
      playback.position.value,
    );
    if (nearestIndex == null) return;
    editorNotifier.selectPoint(nearestIndex);
    playback.seekTo(points[nearestIndex].time);
  }

  /// 선택한 점에서 step만큼 떨어진 점을 선택하고 그 시각으로 이동
  void _selectPointByStep(
    EditorNotifier editorNotifier,
    EditorState editorState,
    int step,
  ) {
    final int? selectedPointIndex = editorState.selectedPointIndex;
    if (selectedPointIndex == null) return;
    final int steppedIndex = PointNavigation.toSteppedIndex(
      selectedPointIndex,
      step,
      editorState.points.length,
    );
    editorNotifier.selectPoint(steppedIndex);
    playback.seekTo(editorState.points[steppedIndex].time);
  }

  /// 한 줄 배치: 자식 순서대로 등장 지연을 줌
  Widget _buildLine(List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
      child: Row(
        children: <Widget>[
          for (final (int childIndex, Widget child) in children.indexed)
            if (child is Spacer || child is Expanded)
              child
            else
              Padding(
                padding: EdgeInsets.only(
                  right: childIndex == children.length - 1 ? 0 : BsSpacing.xs,
                ),
                child: BsRiseIn(
                  delay: BsMotion.staggerStep * childIndex,
                  child: child,
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildHint(String message) {
    return Expanded(
      child: BsRiseIn(
        child: Padding(
          padding: const EdgeInsets.only(right: BsSpacing.sm),
          child: Text(
            message,
            maxLines: 2,
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
        ),
      ),
    );
  }

  Widget _buildButton(
    String label,
    VoidCallback onPressed, {
    bool isPrimary = false,
    bool isDestructive = false,
    bool isTextOnly = false,
  }) {
    return BsPillButton(
      label: label,
      isCompact: true,
      isPrimary: isPrimary,
      isDestructive: isDestructive,
      isTextOnly: isTextOnly,
      onPressed: onPressed,
    );
  }
}
