import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_match.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_line_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_option_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_free_names.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_color_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_current_color.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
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
      );

  final String presetTitle;
  final String colorTitle;
  final String thicknessTitle;
  final String tailTitle;
  final String fadeTitle;
  final String fadeDescription;
  // 접어 둘 때 여는 줄 이름 (접지 않으면 쓰지 않음)
  final String moreTitle;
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
    required this.canToggleFadeOut,
  });

  final TrajectoryStylePanelTexts texts;
  final TrajectoryStyle shown;
  final TrajectoryStyle saved;
  final bool hasAllLineStyles;
  // 무료여도 자동 페이드는 바꿀 수 있는가
  final bool canToggleFadeOut;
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
  bool get _isFadeLocked => _isLocked && !widget.canToggleFadeOut;

  @override
  Widget build(BuildContext context) {
    const Widget gap = SizedBox(height: BsSpacing.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildPresetPanel(),
        gap,
        _buildColorPanel(),
        gap,
        if (widget.isDetailCollapsible)
          _buildCollapsibleDetail()
        else ...<Widget>[
          _buildLinePanel(),
          gap,
          BsPanel(child: _buildFadeRow()),
        ],
      ],
    );
  }

  Widget _buildPresetPanel() {
    final String? selectedPresetId = findShownPresetId(
      widget.shown,
      hasAllLineStyles: widget.hasAllLineStyles,
    );
    return TrajectoryOptionPanel(
      title: widget.texts.presetTitle,
      count: trajectoryPresets.length,
      freeName: _isLocked
          ? TrajectoryFreeNames.preset(AppLocalizations.of(context))
          : null,
      child: TrajectoryPresetPicker(
        rowCount: 2,
        selectedPresetId: selectedPresetId,
        hasAllLineStyles: widget.hasAllLineStyles,
        onPicked: (TrajectoryPreset preset) =>
            widget.onSave(preset.styleKeepingUserChoices(widget.saved)),
        onLockedPicked: (TrajectoryPreset preset) =>
            widget.onLocked(preset.styleKeepingUserChoices(widget.saved)),
      ),
    );
  }

  Widget _buildColorPanel() {
    return TrajectoryOptionPanel(
      title: widget.texts.colorTitle,
      trailing: TrajectoryCurrentColor(style: widget.shown),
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

  /// 첫 실행: 여는 줄과 내용을 한 판에, 화살표는 펼침 상태 (#1005)
  Widget _buildCollapsibleDetail() {
    return BsPanel(
      child: BsAnimatedSize(
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            BsListRow(
              title: widget.texts.moreTitle,
              isToggledOn: _isDetailOpen,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_isLocked) const BsLockMark(),
                  Icon(
                    _isDetailOpen
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: BsColors.textMeta,
                  ),
                ],
              ),
              onPressed: () => setState(() => _isDetailOpen = !_isDetailOpen),
            ),
            if (_isDetailOpen) ...<Widget>[
              _buildLinePanel(isEmbedded: true),
              _buildFadeRow(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLinePanel({bool isEmbedded = false}) {
    final TrajectoryStyle shown = widget.shown;
    return TrajectoryLinePanel(
      isEmbedded: isEmbedded,
      thicknessTitle: widget.texts.thicknessTitle,
      tailTitle: widget.texts.tailTitle,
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

  Widget _buildFadeRow() {
    final TrajectoryStyle shown = widget.shown;
    return BsListRow(
      icon: BsRowIcons.fadeOut,
      title: widget.texts.fadeTitle,
      description: widget.texts.fadeDescription,
      trailing: _isFadeLocked
          ? const BsLockMark()
          : BsSwitch(isOn: shown.isFadeOutEnabled),
      isToggledOn: shown.isFadeOutEnabled,
      onPressed: () {
        final bool isEnabled = !shown.isFadeOutEnabled;
        if (_isFadeLocked) {
          widget.onLocked(shown.copyWith(isFadeOutEnabled: isEnabled));
        } else {
          // 저장값에 이 값만 바꿔 저장 (무료의 보이는 값으로 덮으면 고른 모양을 잃음)
          widget.onSave(widget.saved.copyWith(isFadeOutEnabled: isEnabled));
        }
      },
    );
  }
}
