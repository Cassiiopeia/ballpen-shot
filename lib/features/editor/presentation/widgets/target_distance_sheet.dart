import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_texts.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_text_input_field.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 타깃 거리 입력 시트 (기록 탭): 보여 주는 단위로 숫자 입력 > 확인, 비우고 확인하면 거리 지움
class TargetDistanceSheet extends StatefulWidget {
  const TargetDistanceSheet({
    super.key,
    required this.distance,
    required this.displayUnit,
  });

  final FlightDistance? distance;
  final DistanceUnit displayUnit;

  static const String title = '타깃 거리';
  static const String confirmLabel = '확인';

  /// 시트 결과: 그냥 닫으면 null, 확인이면 (distance: 입력 거리, 비웠으면 null)
  static Future<({FlightDistance? distance})?> show({
    required BuildContext context,
    required FlightDistance? distance,
    required DistanceUnit displayUnit,
  }) {
    return showBsBottomSheet<({FlightDistance? distance})>(
      context: context,
      builder: (BuildContext sheetContext) =>
          TargetDistanceSheet(distance: distance, displayUnit: displayUnit),
    );
  }

  /// 입력 글자 > 거리 (빈칸: 지움 = (distance: null), 숫자가 아니거나 범위 밖: null = 확인 불가)
  static ({FlightDistance? distance})? parseInput(
    String text,
    DistanceUnit unit,
  ) {
    final String trimmedText = text.trim();
    if (trimmedText.isEmpty) return (distance: null);
    final double? distance = double.tryParse(trimmedText);
    if (distance == null || !FlightDistance.isValidDistance(distance)) {
      return null;
    }
    return (distance: FlightDistance(distance: distance, unit: unit));
  }

  @override
  State<TargetDistanceSheet> createState() => _TargetDistanceSheetState();
}

class _TargetDistanceSheetState extends State<TargetDistanceSheet> {
  // 숫자·소수점만 (최대 4자리 + 소수 1자리)
  static final TextInputFormatter _distanceInputFormatter =
      FilteringTextInputFormatter.allow(RegExp(r'^\d{0,4}(\.\d?)?'));

  late final TextEditingController _controller = TextEditingController(
    text: switch (widget.distance) {
      final FlightDistance distance =>
        '${distance.distanceIn(widget.displayUnit).round()}',
      null => '',
    },
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // 키보드가 올라오면 시트를 그 위로
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            TargetDistanceSheet.title,
            style: BsTypography.sectionTitle,
          ),
          const SizedBox(height: BsSpacing.lg),
          BsTextInputField(
            controller: _controller,
            hint: ShotMarkerTexts.toUnitSymbol(widget.displayUnit),
            style: BsSurfaceStyle.outlined,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[_distanceInputFormatter],
            isAutofocused: true,
          ),
          const SizedBox(height: BsSpacing.lg),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (BuildContext context, TextEditingValue inputValue, _) {
              final ({FlightDistance? distance})? parsedInput =
                  TargetDistanceSheet.parseInput(
                    inputValue.text,
                    widget.displayUnit,
                  );
              return Row(
                children: <Widget>[
                  Expanded(
                    child: BsPillButton(
                      label: BsLabels.cancel,
                      isExpanded: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: BsSpacing.md),
                  Expanded(
                    child: BsPillButton(
                      label: TargetDistanceSheet.confirmLabel,
                      isPrimary: true,
                      isExpanded: true,
                      onPressed: parsedInput == null
                          ? null
                          : () => Navigator.of(context).pop(parsedInput),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
