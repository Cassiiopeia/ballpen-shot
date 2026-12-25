import 'package:flutter/material.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/flight_numbering.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_fade.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_choice_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 타구 목록 시트: 번호·시각·자동/수동 한 줄씩 > 새 타구, 고르면 닫히며 그 타구 번호(flights 안 위치)를 알림
class EditorFlightListSheet extends StatelessWidget {
  const EditorFlightListSheet({
    super.key,
    required this.flights,
    required this.selectedFlightIndex,
  });

  final List<BallFlight> flights;
  final int? selectedFlightIndex;

  // 새 타구를 고른 경우의 돌려주는 값 (타구 번호는 0부터)
  static const int newFlightChoice = -1;

  /// 시트를 띄우고 고른 타구 번호(flights 안 위치) 또는 newFlightChoice를 돌려받음 (그냥 닫으면 null)
  static Future<int?> show({
    required BuildContext context,
    required List<BallFlight> flights,
    required int? selectedFlightIndex,
  }) {
    return showBsBottomSheet<int>(
      context: context,
      builder: (BuildContext sheetContext) => EditorFlightListSheet(
        flights: flights,
        selectedFlightIndex: selectedFlightIndex,
      ),
    );
  }

  /// "타구 2 · 0:13 · 자동" (읽기 도구용 줄 이름)
  static String toRowLabel(
    AppLocalizations texts, {
    required int flightNumber,
    required BallFlight flight,
  }) => '${texts.editorShotName(flightNumber)} · ${_toRowValue(texts, flight)}';

  /// "0:13 · 자동"
  static String _toRowValue(AppLocalizations texts, BallFlight flight) {
    final Duration markerTime = flight.markerTime ?? Duration.zero;
    return '${PlaybackTimeFormatter.formatWholeSeconds(markerTime)}'
        ' · ${flight.impactTime != null ? texts.commonAuto : texts.editorManualShot}';
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsSheetTitle(texts.editorPickShot),
        const SizedBox(height: BsSpacing.md),
        Flexible(
          child: BsBottomFade(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final (int flightIndex, BallFlight flight)
                      in flights.indexed)
                    if (FlightNumbering.numberOf(flights, flightIndex)
                        case final int flightNumber) ...<Widget>[
                      if (flightIndex > 0) const SizedBox(height: BsSpacing.sm),
                      BsSheetChoiceRow(
                        title: texts.editorShotName(flightNumber),
                        valueText: _toRowValue(texts, flight),
                        semanticLabel: toRowLabel(
                          texts,
                          flightNumber: flightNumber,
                          flight: flight,
                        ),
                        isSelected: flightIndex == selectedFlightIndex,
                        trailing: _buildSelectedMark(
                          flightIndex == selectedFlightIndex,
                        ),
                        onPressed: () => Navigator.of(context).pop(flightIndex),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: texts.editorNewShot,
          icon: Icons.add_rounded,
          isTextOnly: true,
          isExpanded: true,
          onPressed: () => Navigator.of(context).pop(newFlightChoice),
        ),
      ],
    );
  }

  /// 지금 고른 타구 줄만 체크 표시
  Widget _buildSelectedMark(bool isSelected) {
    return SizedBox.square(
      dimension: BsSizes.icon,
      child: isSelected
          ? const Icon(
              Icons.check_rounded,
              size: BsSizes.icon,
              color: BsColors.textPrimary,
            )
          : null,
    );
  }
}
