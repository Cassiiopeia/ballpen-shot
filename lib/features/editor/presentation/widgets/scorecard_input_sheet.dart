import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/scorecard_style_card_row.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_fade.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_height_reporter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/components/bs_text_input_field.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_option_labels.dart';

/// 스코어 표시 입력 시트: 모양 카드 > 이름·골프장 > 홀·샷·스코어 > 파·자리, 바꾸는 대로 onChanged
/// 위 영상이 보이도록 높이를 제한하고 배경을 어둡게 하지 않음, 가린 높이를 알려 편집 화면이 영상을 위로 맞춤
class ScorecardInputSheet extends StatefulWidget {
  const ScorecardInputSheet({
    super.key,
    required this.initial,
    required this.onChanged,
  });

  final ShotScorecard initial;
  final ValueChanged<ShotScorecard> onChanged;

  // 시트가 차지하는 화면 높이 상한 비율 (키보드가 있으면 남은 높이 기준)
  static const double _maximumHeightFraction = 0.55;
  static const double _maximumHeightFractionOverKeyboard = 0.55;

  /// 확인이면 true, 그냥 닫으면 null
  static Future<bool?> show({
    required BuildContext context,
    required ShotScorecard initial,
    required ValueChanged<ShotScorecard> onChanged,
    required ValueChanged<double> onCoveredHeightChanged,
  }) {
    return showBsBottomSheet<bool>(
      context: context,
      isScrimVisible: false,
      wrapFrame: (Widget frame) => BsHeightReporter(
        onHeightChanged: onCoveredHeightChanged,
        child: frame,
      ),
      builder: (BuildContext sheetContext) =>
          ScorecardInputSheet(initial: initial, onChanged: onChanged),
    );
  }

  @override
  State<ScorecardInputSheet> createState() => _ScorecardInputSheetState();
}

class _ScorecardInputSheetState extends State<ScorecardInputSheet> {
  late ShotScorecard _scorecard = widget.initial;
  late final TextEditingController _playerName = TextEditingController(
    text: widget.initial.playerName,
  );
  late final TextEditingController _courseName = TextEditingController(
    text: widget.initial.courseName,
  );
  late final TextEditingController _hole = _numberController(
    widget.initial.hole,
  );
  late final TextEditingController _shotNumber = _numberController(
    widget.initial.shotNumber,
  );
  late final TextEditingController _strokes = _numberController(
    widget.initial.strokes,
  );

  static TextEditingController _numberController(int? number) =>
      TextEditingController(text: number?.toString() ?? '');

  @override
  void dispose() {
    _playerName.dispose();
    _courseName.dispose();
    _hole.dispose();
    _shotNumber.dispose();
    _strokes.dispose();
    super.dispose();
  }

  void _change(ShotScorecard next) {
    if (next == _scorecard) return;
    setState(() => _scorecard = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final double keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double maximumHeight = keyboardHeight > 0
        ? (screenHeight - keyboardHeight) *
              ScorecardInputSheet._maximumHeightFractionOverKeyboard
        : screenHeight * ScorecardInputSheet._maximumHeightFraction;
    final AppLocalizations texts = AppLocalizations.of(context);
    return Padding(
      // 키보드가 올라오면 시트를 그 위로
      padding: EdgeInsets.only(bottom: keyboardHeight),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maximumHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            BsSheetTitle(texts.editorScorecardTitle),
            const SizedBox(height: BsSpacing.md),
            Flexible(
              child: BsBottomFade(
                child: SingleChildScrollView(child: _buildFields(texts)),
              ),
            ),
            const SizedBox(height: BsSpacing.md),
            BsPillButton(
              label: texts.commonConfirm,
              isPrimary: true,
              isExpanded: true,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFields(AppLocalizations texts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Consumer(
          builder: (BuildContext context, WidgetRef ref, Widget? _) =>
              ScorecardStyleCardRow(
                scorecard: _scorecard,
                hasAllStyles: ref.watch(
                  featureAccessProvider.select(
                    (FeatureAccess access) => access.hasAllScorecardStyles,
                  ),
                ),
                onLockedPressed: () =>
                    unawaited(showProOfferSheet(context, ref)),
                onSelected: (ScorecardStyle style) =>
                    _change(_scorecard.copyWith(style: style)),
              ),
        ),
        const SizedBox(height: BsSpacing.md),
        EditorOptionPair(
          first: _buildTextField(
            texts.editorScorecardName,
            _playerName,
            ShotScorecard.maximumPlayerNameLength,
            (String text) => _scorecard.copyWith(playerName: text),
          ),
          second: _buildTextField(
            texts.editorScorecardCourse,
            _courseName,
            ShotScorecard.maximumCourseNameLength,
            (String text) => _scorecard.copyWith(courseName: text),
          ),
        ),
        const SizedBox(height: BsSpacing.sm),
        EditorOptionPair(
          first: _buildNumberField(
            texts.editorScorecardHole,
            _hole,
            ShotScorecard.maximumHole,
            (int? number) => _scorecard.copyWith(hole: () => number),
          ),
          second: _buildNumberField(
            texts.editorScorecardShot,
            _shotNumber,
            ShotScorecard.maximumShotNumber,
            (int? number) => _scorecard.copyWith(shotNumber: () => number),
          ),
          third: _buildNumberField(
            texts.editorScorecardScore,
            _strokes,
            ShotScorecard.maximumStrokes,
            (int? number) => _scorecard.copyWith(strokes: () => number),
          ),
        ),
        const SizedBox(height: BsSpacing.sm),
        EditorOptionPair(
          first: _buildParField(texts),
          second: _buildPlacementField(texts),
        ),
      ],
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller,
    int maximumLength,
    ShotScorecard Function(String text) withText,
  ) {
    return EditorOptionField(
      label: label,
      child: BsTextInputField(
        controller: controller,
        hint: label,
        isDense: true,
        style: BsSurfaceStyle.raised,
        inputFormatters: <TextInputFormatter>[
          LengthLimitingTextInputFormatter(maximumLength),
        ],
        onChanged: (String text) => _change(withText(text.trim())),
      ),
    );
  }

  /// 숫자 칸: 1..maximum 밖의 입력은 받지 않음, 비우면 표시에서 빠짐
  Widget _buildNumberField(
    String label,
    TextEditingController controller,
    int maximum,
    ShotScorecard Function(int? number) withNumber,
  ) {
    return EditorOptionField(
      label: label,
      child: BsTextInputField(
        controller: controller,
        hint: '1~$maximum',
        shouldShrinkHint: true,
        isDense: true,
        style: BsSurfaceStyle.raised,
        keyboardType: TextInputType.number,
        inputFormatters: <TextInputFormatter>[
          TextInputFormatter.withFunction((
            TextEditingValue before,
            TextEditingValue after,
          ) {
            if (after.text.isEmpty) return after;
            final int? number = int.tryParse(after.text);
            return number != null && number >= 1 && number <= maximum
                ? after
                : before;
          }),
        ],
        onChanged: (String text) => _change(withNumber(int.tryParse(text))),
      ),
    );
  }

  Widget _buildParField(AppLocalizations texts) {
    return EditorOptionField(
      label: texts.editorScorecardPar,
      child: BsSegmentedControl<int?>(
        options: <BsSegmentOption<int?>>[
          BsSegmentOption<int?>(label: texts.commonNone, value: null),
          for (final int par in ShotScorecard.parChoices)
            BsSegmentOption<int?>(label: '$par', value: par),
        ],
        selectedValue: _scorecard.par,
        onChanged: (int? par) => _change(_scorecard.copyWith(par: () => par)),
      ),
    );
  }

  Widget _buildPlacementField(AppLocalizations texts) {
    return EditorOptionField(
      label: texts.editorPosition,
      child: BsSegmentedControl<ScorecardPlacement>(
        options: <BsSegmentOption<ScorecardPlacement>>[
          for (final ScorecardPlacement placement in ScorecardPlacement.values)
            BsSegmentOption<ScorecardPlacement>(
              label: ShotOptionLabels.toPlacementLabel(texts, placement),
              value: placement,
            ),
        ],
        selectedValue: _scorecard.placement,
        onChanged: (ScorecardPlacement placement) =>
            _change(_scorecard.copyWith(placement: placement)),
      ),
    );
  }
}
