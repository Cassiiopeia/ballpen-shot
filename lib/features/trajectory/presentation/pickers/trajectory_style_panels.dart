import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_line_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_option_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_color_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_picker.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_lock_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_switch.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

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

  /// 번역 > 판이 받는 글 묶음 (설정의 새 영상의 선, 첫 실행, 보관함 선 바꾸기)
  factory TrajectoryStylePanelTexts.of(AppLocalizations texts) =>
      TrajectoryStylePanelTexts(
        presetTitle: texts.lineStylePresetTitle,
        colorTitle: texts.lineStyleColorTitle,
        thicknessTitle: texts.lineStyleThicknessTitle,
        tailTitle: texts.lineStyleTailTitle,
        fadeTitle: texts.lineStyleFadeTitle,
        fadeDescription: texts.lineStyleFadeDescription,
        moreTitle: texts.lineStyleMoreTitle,
        thicknessLabels: <String>[
          texts.lineThicknessThin,
          texts.lineThicknessMedium,
          texts.lineThicknessThick,
        ],
        tailLabels: <String>[
          texts.lineTailFull,
          texts.lineTailLong,
          texts.lineTailShort,
        ],
        toPresetName: (TrajectoryPreset preset) =>
            texts.linePresetName(preset.id, preset.name),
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
    return TrajectoryOptionPanel(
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
    return TrajectoryOptionPanel(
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
    return TrajectoryLinePanel(
      thicknessTitle: widget.texts.thicknessTitle,
      tailTitle: widget.texts.tailTitle,
      thicknessLabels: widget.texts.thicknessLabels,
      tailLabels: widget.texts.tailLabels,
      selectedThickness: shown.thickness,
      selectedTail: shown.tail,
      isLocked: _isLocked,
      onThicknessPicked: (double thickness) =>
          widget.onSave(shown.copyWith(thickness: thickness)),
      onLockedThicknessPicked: (double thickness) =>
          widget.onLocked(shown.copyWith(thickness: thickness)),
      onTailPicked: (TrajectoryTail tail) =>
          widget.onSave(shown.copyWith(tail: tail)),
      onLockedTailPicked: (TrajectoryTail tail) =>
          widget.onLocked(shown.copyWith(tail: tail)),
    );
  }

  Widget _buildFadePanel() {
    final TrajectoryStyle shown = widget.shown;
    return BsPanel(
      child: BsListRow(
        icon: BsRowIcons.fadeOut,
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
}
