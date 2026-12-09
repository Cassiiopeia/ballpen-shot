import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_candidate_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_removal_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_situation.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/application/point_navigation.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_line.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_action_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_navigator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_impact_pick_row.dart';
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

/// 타구 줄 (영상 아래, 모든 탭 공통): 지금 할 수 있는 일만 보여 주고 주 버튼은 하나 (점 편집 중에는 없음, 삭제는 위험 모양)
/// 상황 5가지: 궤적 없음(점 찍기, 분석할 수 있으면 타격 순간 고르기), 선택 안 함(타구 이동), 타구 선택(타구 이동 + 동작 아이콘), 점 편집 중(이전 점·다음 점·점 번호·점 삭제), 후보 선택(궤적 만들기)
/// 타격 순간 고르기·고른 순간 분석 중·점 이어 찍기는 EditorImpactPickRow (#313)
/// 상황이 바뀌면 버튼이 아래에서 올라오며 순서대로 등장
class EditorContextRow extends ConsumerWidget {
  const EditorContextRow({super.key, required this.playback});

  final EditorPlayback playback;

  static const String _analyzingHint = '분석이 끝나면 선이 그려져요';
  static const String _noTrajectoryHint = '공이 맞는 장면에서 멈추고\n점을 찍어 궤적을 만들어요';
  static const String playingHint = '멈추면 점을 찍을 수 있어요';
  static const String _candidateHint = '이 장면에서 공이 출발한 것 같아요';
  static const String addPointLabel = '점 찍기';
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
      impactPickState: ref.watch(impactPickProvider),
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
      EditorSituation.noTrajectory =>
        _canPickImpact(autoTrackState)
            ? EditorImpactPickRow(playback: playback, situation: situation)
            : _buildNoTrajectoryRow(
                editorNotifier,
                isAnalyzing: autoTrackState.status == AutoTrackStatus.analyzing,
              ),
      EditorSituation.noFlightSelected => Align(
        alignment: Alignment.centerLeft,
        child: EditorFlightNavigator(playback: playback),
      ),
      EditorSituation.trajectorySelected => EditorFlightActionRow(
        playback: playback,
      ),
      EditorSituation.editingPoint => _buildEditingPointRow(
        editorNotifier,
        ref.read(editorNoticeProvider.notifier),
        editorState,
      ),
      EditorSituation.candidateSelected => _buildCandidateRow(
        editorNotifier,
        ref.read(autoTrackProvider.notifier),
        autoTrackState,
      ),
      EditorSituation.pickingImpact ||
      EditorSituation.analyzingPickedImpact ||
      EditorSituation.placingPoints => EditorImpactPickRow(
        playback: playback,
        situation: situation,
      ),
    };
  }

  /// 타격 순간 고르기를 쓸 수 있는지: 분석할 영상이 있고 자동 분석 중이 아님
  static bool _canPickImpact(AutoTrackState autoTrackState) =>
      autoTrackState.canAnalyze &&
      autoTrackState.status != AutoTrackStatus.analyzing;

  /// 안내 문구(분석 중에는 기다림 안내) > 점 찍기 (재생 중에는 문구만)
  Widget _buildNoTrajectoryRow(
    EditorNotifier editorNotifier, {
    required bool isAnalyzing,
  }) {
    return ValueListenableBuilder<bool>(
      valueListenable: playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        return _buildLine(<Widget>[
          _buildHint(
            isPlaying
                ? playingHint
                : (isAnalyzing ? _analyzingHint : _noTrajectoryHint),
          ),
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

  /// 이전 점, 다음 점 > 점 번호(남는 폭) > 닫기(X), 점 삭제(위험 동작)
  Widget _buildEditingPointRow(
    EditorNotifier editorNotifier,
    EditorNoticeNotifier noticeNotifier,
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
      Expanded(
        child: _buildPointPosition(
          editorState.selectedFlight!,
          selectedPointIndex,
        ),
      ),
      BsIconButton(
        icon: Icons.close_rounded,
        semanticLabel: finishPointEditLabel,
        hasBackground: false,
        onPressed: () => editorNotifier.selectPoint(null),
      ),
      _buildButton(
        removePointLabel,
        () => removePointWithNotice(
          editorNotifier: editorNotifier,
          noticeNotifier: noticeNotifier,
          editorState: editorState,
          pointIndex: selectedPointIndex,
        ),
        isDestructive: true,
      ),
    ]);
  }

  /// 점 번호 '4/8' (손잡이 있는 점 기준), 아래 줄에 역할 (처음·정점·끝, 그 외는 빈 줄)
  Widget _buildPointPosition(BallFlight flight, int pointIndex) {
    final List<TrajectoryPoint> points = flight.points;
    if (pointIndex >= points.length) return const SizedBox.shrink();
    final List<int> handleIndexes = PointNavigation.toHandleIndexes(flight);
    final String? role = PointNavigation.toRoleLabel(points, pointIndex);
    // 좁은 화면·큰 글자에서는 남는 폭에 맞춰 줄임
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '${handleIndexes.indexOf(pointIndex) + 1}/${handleIndexes.length}',
            style: BsTypography.label,
          ),
          // 역할이 없는 점도 같은 높이 (라벨 높이가 점마다 들쭉날쭉하지 않게)
          Text(
            role ?? ' ',
            maxLines: 1,
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
        ],
      ),
    );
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
      PointNavigation.toHandleIndexes(editorState.selectedFlight!),
    );
    editorNotifier.selectPoint(steppedIndex);
    playback.seekTo(editorState.points[steppedIndex].time);
  }

  Widget _buildLine(List<Widget> children) =>
      EditorContextLine(children: children);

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
