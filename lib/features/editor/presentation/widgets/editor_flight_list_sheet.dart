import 'package:flutter/material.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/flight_numbering.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_choice_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 타구 목록 시트: 번호·시각·자동/수동 한 줄씩 > 새 타구, 고르면 닫히며 그 타구 번호(flights 안 위치)를 알림
class EditorFlightListSheet extends StatelessWidget {
  const EditorFlightListSheet({
    super.key,
    required this.flights,
    required this.selectedFlightIndex,
  });

  final List<BallFlight> flights;
  final int? selectedFlightIndex;

  static const String title = '타구 고르기';
  static const String autoLabel = '자동';
  static const String manualLabel = '수동';
  static const String addFlightLabel = '새 타구';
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
  static String toRowLabel({
    required int flightNumber,
    required BallFlight flight,
  }) => '${FlightNumbering.toName(flightNumber)} · ${_toRowValue(flight)}';

  /// "0:13 · 자동"
  static String _toRowValue(BallFlight flight) {
    final Duration markerTime = flight.markerTime ?? Duration.zero;
    return '${PlaybackTimeFormatter.formatWholeSeconds(markerTime)}'
        ' · ${flight.impactTime != null ? autoLabel : manualLabel}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const BsSheetTitle(title),
        const SizedBox(height: BsSpacing.md),
        Flexible(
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
                      title: FlightNumbering.toName(flightNumber),
                      valueText: _toRowValue(flight),
                      semanticLabel: toRowLabel(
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
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: addFlightLabel,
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
