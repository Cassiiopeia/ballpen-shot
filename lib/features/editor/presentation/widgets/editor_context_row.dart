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
import 'package:ballpen_shot/features/editor/application/point_add_notifier.dart';
import 'package:ballpen_shot/features/editor/application/point_navigation.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_line.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_plate.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_action_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_navigator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_impact_pick_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_position.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 타구 줄 (영상 위 가운데에 겹침, 모든 탭 공통): 지금 할 수 있는 일만 보여 주고 주 버튼은 하나 (점 편집 중에는 없음, 삭제는 위험 모양) (#407)
/// 검정 반투명 알약 안에 놓임: 타구 선택 상황은 내용 폭만큼(칩), 안내·점 편집·고르기 상황은 가득
/// 상황 6가지: 궤적 없음(점 찍기, 분석할 수 있으면 치는 순간 지정), 선택 안 함(타구 이동), 타구 선택(타구 이동 + 동작 아이콘), 점 편집 중(이전 점·다음 점·점 번호·점 삭제), 점 추가 중(안내·완료), 후보 선택(궤적 만들기)
/// 치는 순간 지정·고른 순간 분석 중·점 이어 찍기는 EditorImpactPickRow (#313)
/// 상황이 바뀌면 버튼이 아래에서 올라오며 순서대로 등장
class EditorContextRow extends ConsumerWidget {
  const EditorContextRow({super.key, required this.playback});

  final EditorPlayback playback;

  // 내용 폭만큼만 차지하는 칩 상황 (나머지는 안내 문구가 있어 가득)
  static const Set<EditorSituation> _chipSituations = <EditorSituation>{
    EditorSituation.noFlightSelected,
    EditorSituation.trajectorySelected,
  };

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
      isAddingPoint: ref.watch(pointAddProvider),
    );
    // 분석 중인데 선이 아직 없으면 할 일이 없어 줄을 비움 (진행은 아래 판)
    if (situation == EditorSituation.noTrajectory &&
        autoTrackState.status == AutoTrackStatus.analyzing) {
      return const SizedBox(height: BsSizes.editorVideoContextStripHeight);
    }
    // 큰 글자에서 두 줄이 되면 높아짐
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: BsSizes.editorVideoContextStripHeight,
      ),
      child: AnimatedSwitcher(
        duration: BsMotion.resolve(context, BsMotion.fast),
        layoutBuilder: EditorContextPlate.layoutSwitchingPlates,
        child: KeyedSubtree(
          key: ValueKey<EditorSituation>(situation),
          child: EditorContextPlate(
            isFullWidth: !_chipSituations.contains(situation),
            child: _buildRow(ref, situation, editorState, autoTrackState),
          ),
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
            : _buildNoTrajectoryRow(editorNotifier),
      EditorSituation.noFlightSelected => EditorFlightNavigator(
        playback: playback,
      ),
      EditorSituation.trajectorySelected => EditorFlightActionRow(
        playback: playback,
      ),
      EditorSituation.editingPoint => _buildEditingPointRow(
        ref.context,
        AppLocalizations.of(ref.context),
        editorNotifier,
        ref.read(editorNoticeProvider.notifier),
        editorState,
      ),
      EditorSituation.addingPoint => _buildAddingPointRow(
        AppLocalizations.of(ref.context),
        ref.read(pointAddProvider.notifier),
      ),
      EditorSituation.candidateSelected => _buildCandidateRow(
        AppLocalizations.of(ref.context),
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

  /// 치는 순간 지정를 쓸 수 있는지: 분석할 영상이 있고 자동 분석 중이 아님
  static bool _canPickImpact(AutoTrackState autoTrackState) =>
      autoTrackState.canAnalyze &&
      autoTrackState.status != AutoTrackStatus.analyzing;

  /// 안내 문구 > 점 찍기 (재생 중에는 문구만)
  Widget _buildNoTrajectoryRow(EditorNotifier editorNotifier) {
    return ValueListenableBuilder<bool>(
      valueListenable: playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        final AppLocalizations texts = AppLocalizations.of(context);
        return _buildLine(<Widget>[
          EditorContextHint(
            isPlaying
                ? texts.editorPauseToAddHint
                : texts.editorPauseAtImpactHint,
          ),
          if (!isPlaying)
            BsPillButton(
              label: texts.editorAddPoint,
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

  /// 안내 > 완료(주 버튼)
  Widget _buildAddingPointRow(
    AppLocalizations texts,
    PointAddNotifier pointAddNotifier,
  ) {
    return EditorContextLine(
      children: <Widget>[
        EditorContextHint(texts.editorAppendPointHint),
        BsPillButton(
          label: texts.commonDone,
          isCompact: true,
          isPrimary: true,
          onPressed: pointAddNotifier.finish,
        ),
      ],
    );
  }

  /// 이전 점, 다음 점 > 점 번호(남는 폭) > 닫기(X), 점 삭제(위험 동작)
  /// 큰 글자이거나 폭이 모자라면 줄을 바꿔 모든 버튼이 보임
  Widget _buildEditingPointRow(
    BuildContext context,
    AppLocalizations texts,
    EditorNotifier editorNotifier,
    EditorNoticeNotifier noticeNotifier,
    EditorState editorState,
  ) {
    final int? selectedPointIndex = editorState.selectedPointIndex;
    if (selectedPointIndex == null) return const SizedBox.shrink();
    final Widget position = EditorPointPosition(
      flight: editorState.selectedFlight!,
      pointIndex: selectedPointIndex,
    );
    final List<Widget> buttons = <Widget>[
      _buildButton(
        texts.editorPreviousPoint,
        semanticLabel: texts.editorPreviousPointSemanticLabel,
        () => _selectPointByStep(editorNotifier, editorState, _previousStep),
        isDense: true,
      ),
      _buildButton(
        texts.editorNextPoint,
        semanticLabel: texts.editorNextPointSemanticLabel,
        () => _selectPointByStep(editorNotifier, editorState, _nextStep),
        isDense: true,
      ),
      Expanded(child: position),
      BsIconButton(
        icon: Icons.close_rounded,
        semanticLabel: texts.editorFinishPointEdit,
        hasBackground: false,
        onPressed: () => editorNotifier.selectPoint(null),
      ),
      _buildButton(
        texts.editorDeletePoint,
        semanticLabel: texts.editorDeletePointSemanticLabel,
        () => removePointWithNotice(
          editorNotifier: editorNotifier,
          noticeNotifier: noticeNotifier,
          editorState: editorState,
          pointIndex: selectedPointIndex,
        ),
        isDestructive: true,
        isDense: true,
      ),
    ];
    return _buildLine(buttons);
  }

  /// 안내 문구 > 취소, 궤적 만들기(주 버튼)
  Widget _buildCandidateRow(
    AppLocalizations texts,
    EditorNotifier editorNotifier,
    AutoTrackNotifier autoTrackNotifier,
    AutoTrackState autoTrackState,
  ) {
    return _buildLine(<Widget>[
      EditorContextHint(texts.editorCandidateQuestion),
      _buildButton(
        texts.commonCancel,
        () => autoTrackNotifier.selectPossible(null),
        isTextOnly: true,
      ),
      _buildButton(
        texts.editorCreateLine,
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

  Widget _buildButton(
    String label,
    VoidCallback onPressed, {
    String? semanticLabel,
    bool isPrimary = false,
    bool isDestructive = false,
    bool isTextOnly = false,
    bool isDense = false,
  }) {
    return BsPillButton(
      label: label,
      semanticLabel: semanticLabel,
      isCompact: true,
      isDense: isDense,
      isPrimary: isPrimary,
      isDestructive: isDestructive,
      isTextOnly: isTextOnly,
      onPressed: onPressed,
    );
  }
}
