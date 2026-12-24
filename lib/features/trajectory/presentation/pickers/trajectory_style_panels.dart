import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_color_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_segment_picker.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_lock_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/components/bs_switch.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 선 고르기 판의 문구: 화면 언어마다 하나
class TrajectoryStylePanelTexts {
  const TrajectoryStylePanelTexts({
    required this.presetTitle,
    required this.colorTitle,
    required this.thicknessTitle,
    required this.tailTitle,
    required this.fadeTitle,
    required this.fadeDescription,
    this.toPresetName,
    this.thicknessLabels,
    this.tailLabels,
    this.moreTitle = '',
  });

  static const TrajectoryStylePanelTexts korean = TrajectoryStylePanelTexts(
    presetTitle: '선 모양',
    colorTitle: '색',
    thicknessTitle: '두께',
    tailTitle: '꼬리',
    fadeTitle: '자동 페이드',
    fadeDescription: '착지 후 선이 서서히 사라져요',
  );

  final String presetTitle;
  final String colorTitle;
  final String thicknessTitle;
  final String tailTitle;
  final String fadeTitle;
  final String fadeDescription;
  // 접어 둘 때 여는 줄 이름 (접지 않으면 쓰지 않음)
  final String moreTitle;
  // 프리셋 이름 (null: 앱 기본 이름), 두께·꼬리 선택지 이름 (null: 기본 이름, 순서는 값 순서)
  final String Function(TrajectoryPreset preset)? toPresetName;
  final List<String>? thicknessLabels;
  final List<String>? tailLabels;
}

/// 선 고르기 판 묶음: 모양 > 색 > 두께·꼬리 > 자동 페이드, 설정의 새 영상의 선과 첫 실행이 같이 씀
/// 보이는 값(shown, 무료는 투어 + 색)과 저장값(saved)을 따로 받아, 잠긴 것은 onLocked 로 미리 보기만
class TrajectoryStylePanels extends StatefulWidget {
  const TrajectoryStylePanels({
    super.key,
    required this.texts,
    required this.shown,
    required this.saved,
    required this.hasAllLineStyles,
    required this.onSave,
    required this.onLocked,
    this.isDetailCollapsible = false,
  });

  final TrajectoryStylePanelTexts texts;
  final TrajectoryStyle shown;
  final TrajectoryStyle saved;
  final bool hasAllLineStyles;
  final ValueChanged<TrajectoryStyle> onSave;
  final ValueChanged<TrajectoryStyle> onLocked;
  // 두께·꼬리·페이드를 한 줄 뒤에 접어 둠
  final bool isDetailCollapsible;

  @override
  State<TrajectoryStylePanels> createState() => _TrajectoryStylePanelsState();
}

class _TrajectoryStylePanelsState extends State<TrajectoryStylePanels> {
  bool _isDetailOpen = false;

  bool get _isLocked => !widget.hasAllLineStyles;

  @override
  Widget build(BuildContext context) {
    const Widget gap = SizedBox(height: BsSpacing.md);
    final bool isDetailShown = !widget.isDetailCollapsible || _isDetailOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildPresetPanel(),
        gap,
        _buildColorPanel(),
        if (widget.isDetailCollapsible) ...<Widget>[gap, _buildMoreRow()],
        if (isDetailShown) ...<Widget>[
          gap,
          _buildLinePanel(),
          gap,
          _buildFadePanel(),
        ],
      ],
    );
  }

  Widget _buildPresetPanel() {
    final String? selectedPresetId = trajectoryPresets
        .where((TrajectoryPreset preset) => preset.isSameLook(widget.shown))
        .firstOrNull
        ?.id;
    return _TitledPanel(
      title: widget.texts.presetTitle,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: TrajectoryPresetPicker(
          selectedPresetId: selectedPresetId,
          hasAllLineStyles: widget.hasAllLineStyles,
          toName: widget.texts.toPresetName,
          onPicked: (TrajectoryPreset preset) =>
              widget.onSave(preset.styleKeepingUserChoices(widget.saved)),
          onLockedPicked: (TrajectoryPreset preset) =>
              widget.onLocked(preset.styleKeepingUserChoices(widget.saved)),
        ),
      ),
    );
  }

  Widget _buildColorPanel() {
    return _TitledPanel(
      title: widget.texts.colorTitle,
      child: TrajectoryColorPicker(
        selectedColor: widget.shown.color,
        onPicked: (Color color) => widget.onSave(
          TrajectoryStyleOptions.withColor(
            widget.saved,
            color,
            BsColors.trajectoryPalette,
          ),
        ),
      ),
    );
  }

  Widget _buildMoreRow() {
    return BsPanel(
      child: BsListRow(
        title: widget.texts.moreTitle,
        trailing: _isLocked ? const BsLockMark() : null,
        onPressed: () => setState(() => _isDetailOpen = !_isDetailOpen),
      ),
    );
  }

  Widget _buildLinePanel() {
    final TrajectoryStyle shown = widget.shown;
    return _TitledPanel(
      title: widget.texts.thicknessTitle,
      isLocked: _isLocked,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TrajectorySegmentPicker<double>(
            options: _renamed(
              TrajectorySegmentPicker.thicknessOptions(),
              widget.texts.thicknessLabels,
            ),
            selectedValue: TrajectoryStyleOptions.toNearestThicknessStep(
              shown.thickness,
            ),
            isLocked: _isLocked,
            onPicked: (double thickness) =>
                widget.onSave(shown.copyWith(thickness: thickness)),
            onLockedPicked: (double thickness) =>
                widget.onLocked(shown.copyWith(thickness: thickness)),
          ),
          const SizedBox(height: BsSpacing.xl),
          _TitledPanel.buildTitle(widget.texts.tailTitle, isLocked: _isLocked),
          const SizedBox(height: BsSpacing.md),
          TrajectorySegmentPicker<TrajectoryTail>(
            options: _renamed(
              TrajectorySegmentPicker.tailOptions(),
              widget.texts.tailLabels,
            ),
            selectedValue: shown.tail,
            isLocked: _isLocked,
            onPicked: (TrajectoryTail tail) =>
                widget.onSave(shown.copyWith(tail: tail)),
            onLockedPicked: (TrajectoryTail tail) =>
                widget.onLocked(shown.copyWith(tail: tail)),
          ),
        ],
      ),
    );
  }

  Widget _buildFadePanel() {
    final TrajectoryStyle shown = widget.shown;
    return BsPanel(
      child: BsListRow(
        title: widget.texts.fadeTitle,
        description: widget.texts.fadeDescription,
        trailing: _isLocked
            ? const BsLockMark()
            : BsSwitch(isOn: shown.isFadeOutEnabled),
        isToggledOn: shown.isFadeOutEnabled,
        onPressed: () {
          final TrajectoryStyle changed = shown.copyWith(
            isFadeOutEnabled: !shown.isFadeOutEnabled,
          );
          _isLocked ? widget.onLocked(changed) : widget.onSave(changed);
        },
      ),
    );
  }

  /// 선택지 이름만 바꿈 (names null: 그대로)
  static List<BsSegmentOption<T>> _renamed<T>(
    List<BsSegmentOption<T>> options,
    List<String>? names,
  ) => <BsSegmentOption<T>>[
    for (final (int index, BsSegmentOption<T> option) in options.indexed)
      BsSegmentOption<T>(
        label: names?[index] ?? option.label,
        value: option.value,
        icon: option.icon,
      ),
  ];
}

/// 제목 + 내용 판
class _TitledPanel extends StatelessWidget {
  const _TitledPanel({
    required this.title,
    required this.child,
    this.isLocked = false,
  });

  final String title;
  final Widget child;
  final bool isLocked;

  /// 구역 제목 (잠긴 구역은 옆에 자물쇠)
  static Widget buildTitle(String title, {required bool isLocked}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(title, style: BsTypography.sectionTitle),
      if (isLocked) ...<Widget>[
        const SizedBox(width: BsSpacing.xs),
        const BsLockMark(),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    return BsPanel(
      padding: const EdgeInsets.all(BsSpacing.cardInset),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            buildTitle(title, isLocked: isLocked),
            const SizedBox(height: BsSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}
