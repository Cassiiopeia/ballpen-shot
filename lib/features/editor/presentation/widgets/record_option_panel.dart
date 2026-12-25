import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_target_editing.dart';
import 'package:ballpen_shot/features/editor/application/record_option_group_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_marker_option_field.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/record_distance_option_pair.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/record_number_option_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/record_scorecard_option_row.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/presentation/design/components/bs_edge_fade_scroll.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/components/bs_step_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_option_labels.dart';

/// 기록 탭: 묶음 칩 한 줄(스코어·비거리·모양·크기·라벨·거리·타석, 큰 글자로 넘치면 옆으로 밀기) > 고른 묶음 조절 한 줄 (효과 탭과 같은 틀)
/// 스코어: 입력 시트·보이는 구간, 모양: 타깃 6종, 크기: −/+ 단계·착지에 맞추기, 라벨: 종류·모양, 거리: 입력 시트·단위, 타석: 켬끔, 비거리: 입력 시트·비행 시간 켬끔·단위
/// 바꾸면 바로 영상 위 표식에 반영 (되돌리기 1회), 지금 시각에 표식이 숨어 있으면 보이는 시각으로 이동
class RecordOptionPanel extends ConsumerStatefulWidget {
  const RecordOptionPanel({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  ConsumerState<RecordOptionPanel> createState() => _RecordOptionPanelState();
}

class _RecordOptionPanelState extends ConsumerState<RecordOptionPanel> {
  static const String _sizeDownLabel = '−';
  static const String _sizeUpLabel = '+';

  @override
  void initState() {
    super.initState();
    // 탭을 열 때 표식이 숨은 시각이면 보이는 시각으로
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealMarkers());
  }

  /// 표식이 지금 시각에 숨어 있으면 보이는 구간 시작으로 이동
  void _revealMarkers() {
    if (!mounted) return;
    final Duration? revealTime = EditorTargetEditing.revealTimeFor(
      ref.read(editorProvider),
      widget.playback.position.value,
    );
    if (revealTime != null) widget.playback.seekTo(revealTime);
  }

  @override
  Widget build(BuildContext context) {
    final RecordOptionGroup selectedGroup = ref.watch(
      recordOptionGroupProvider,
    );
    final AppLocalizations texts = AppLocalizations.of(context);
    return EditorOptionPanelScroll(
      children: <Widget>[
        _buildGroupChips(texts, selectedGroup),
        _buildGroupFields(texts, selectedGroup),
      ],
    );
  }

  Widget _buildGroupChips(
    AppLocalizations texts,
    RecordOptionGroup selectedGroup,
  ) {
    return BsEdgeFadeScroll(
      child: Row(
        spacing: BsSpacing.xs,
        children: <Widget>[
          for (final RecordOptionGroup group in RecordOptionGroup.values)
            BsScrollRevealTarget(
              isSelected: group == selectedGroup,
              child: BsFilterChip(
                label: _toGroupLabel(texts, group),
                isDense: true,
                isSelected: group == selectedGroup,
                onPressed: () =>
                    ref.read(recordOptionGroupProvider.notifier).select(group),
              ),
            ),
        ],
      ),
    );
  }

  static String _toGroupLabel(
    AppLocalizations texts,
    RecordOptionGroup group,
  ) => switch (group) {
    RecordOptionGroup.scorecard => texts.editorScorecardScore,
    RecordOptionGroup.shape => texts.editorMarkerShape,
    RecordOptionGroup.size => texts.editorMarkerSize,
    RecordOptionGroup.label => texts.editorMarkerLabel,
    RecordOptionGroup.distance => texts.editorTargetDistance,
    RecordOptionGroup.tee => texts.editorBallSpot,
    RecordOptionGroup.number => texts.editorCarry,
  };

  Widget _buildGroupFields(AppLocalizations texts, RecordOptionGroup group) =>
      switch (group) {
        RecordOptionGroup.scorecard => RecordScorecardOptionRow(
          playback: widget.playback,
        ),
        RecordOptionGroup.shape => _buildEnumField<TargetMarkerShape>(
          texts.editorTargetShape,
          TargetMarkerShape.values,
          (TargetMarkerShape shape) =>
              ShotOptionLabels.toShapeLabel(texts, shape),
          (ShotMarkerSettings markers) => markers.targetShape,
          (ShotMarkerSettings markers, TargetMarkerShape shape) =>
              markers.copyWith(targetShape: shape),
        ),
        RecordOptionGroup.size => EditorOptionPair(
          first: _buildSizeField(texts),
          second: _buildSnapToLandingField(texts),
        ),
        RecordOptionGroup.label => EditorOptionPair(
          firstChoiceLabels: <String>[
            for (final TargetMarkerLabel label in TargetMarkerLabel.values)
              ShotOptionLabels.toLabelKindLabel(texts, label),
          ],
          first: _buildEnumField<TargetMarkerLabel>(
            texts.editorMarkerLabel,
            TargetMarkerLabel.values,
            (TargetMarkerLabel label) =>
                ShotOptionLabels.toLabelKindLabel(texts, label),
            (ShotMarkerSettings markers) => markers.targetLabel,
            (ShotMarkerSettings markers, TargetMarkerLabel label) =>
                markers.copyWith(targetLabel: label),
          ),
          second: _buildLabelStyleField(texts),
          stackedSecond: _buildLabelStyleField(texts, isLabelInline: true),
        ),
        RecordOptionGroup.distance => RecordDistanceOptionPair(
          onDistanceChanged: _revealMarkers,
        ),
        RecordOptionGroup.tee => EditorOptionPair(
          first: EditorMarkerOptionField<bool>(
            label: texts.editorBallSpot,
            options: EditorStyleOptionField.toggleOptions(texts),
            valueOf: (ShotMarkerSettings markers) => markers.isTeeVisible,
            withValue: (ShotMarkerSettings markers, bool isVisible) =>
                markers.copyWith(isTeeVisible: isVisible),
            onSelected: (_) => _revealMarkers(),
          ),
        ),
        RecordOptionGroup.number => RecordNumberOptionRow(
          playback: widget.playback,
        ),
      };

  Widget _buildLabelStyleField(
    AppLocalizations texts, {
    bool isLabelInline = false,
  }) => _buildEnumField<TargetLabelStyle>(
    texts.editorMarkerLabelStyle,
    TargetLabelStyle.values,
    (TargetLabelStyle style) =>
        ShotOptionLabels.toLabelStyleLabel(texts, style),
    (ShotMarkerSettings markers) => markers.targetLabelStyle,
    (ShotMarkerSettings markers, TargetLabelStyle style) =>
        markers.copyWith(targetLabelStyle: style),
    isLabelInline: isLabelInline,
  );

  Widget _buildEnumField<T extends Enum>(
    String label,
    List<T> choices,
    String Function(T choice) labelOf,
    T Function(ShotMarkerSettings markers) valueOf,
    ShotMarkerSettings Function(ShotMarkerSettings markers, T choice)
    withValue, {
    bool isLabelInline = false,
  }) {
    return EditorMarkerOptionField<T>(
      label: label,
      isLabelInline: isLabelInline,
      options: <BsSegmentOption<T>>[
        for (final T choice in choices)
          BsSegmentOption<T>(label: labelOf(choice), value: choice),
      ],
      valueOf: valueOf,
      withValue: withValue,
      onSelected: (_) => _revealMarkers(),
    );
  }

  /// 크기: − 100% + (sizePercentStep씩, 범위 끝이면 그쪽 버튼 꺼짐)
  Widget _buildSizeField(AppLocalizations texts) {
    final int sizePercent = ref.watch(
      editorProvider.select(
        (EditorState state) => state.overlay.markers.sizePercent,
      ),
    );
    void changeSize(int stepDirection) {
      ref
          .read(editorProvider.notifier)
          .updateOverlay(
            (ShotOverlay overlay) => overlay.copyWith(
              markers: overlay.markers.copyWith(
                sizePercent:
                    sizePercent +
                    stepDirection * ShotMarkerSettings.sizePercentStep,
              ),
            ),
          );
    }

    return EditorOptionField(
      label: texts.editorMarkerSize,
      child: Row(
        children: <Widget>[
          BsStepButton(
            label: _sizeDownLabel,
            semanticLabel: texts.editorSmallerMarker,
            onPressed: sizePercent > ShotMarkerSettings.minimumSizePercent
                ? () => changeSize(-1)
                : null,
          ),
          Expanded(
            child: Text(
              '$sizePercent%',
              maxLines: 1,
              textAlign: TextAlign.center,
              style: BsTypography.label.copyWith(color: BsColors.textPrimary),
            ),
          ),
          BsStepButton(
            label: _sizeUpLabel,
            semanticLabel: texts.editorLargerMarker,
            onPressed: sizePercent < ShotMarkerSettings.maximumSizePercent
                ? () => changeSize(1)
                : null,
          ),
        ],
      ),
    );
  }

  /// 자리: 끌어 옮긴 타깃을 착지 점으로 되돌림 (옮긴 적 없으면 꺼짐)
  Widget _buildSnapToLandingField(AppLocalizations texts) {
    final bool hasMovedTarget = ref.watch(
      editorProvider.select(
        (EditorState state) => switch (state.targetFlightIndex) {
          final int flightIndex =>
            state.flights[flightIndex].targetPosition != null,
          null => false,
        },
      ),
    );
    return EditorOptionField(
      label: texts.editorPosition,
      child: BsPillButton(
        label: texts.editorSnapToLanding,
        shouldShrinkLabel: true,
        isCompact: true,
        isDense: true,
        isExpanded: true,
        onPressed: hasMovedTarget
            ? () => EditorTargetEditing.resetTargetToLanding(
                ref.read(editorProvider.notifier),
                ref.read(editorProvider),
              )
            : null,
      ),
    );
  }
}
