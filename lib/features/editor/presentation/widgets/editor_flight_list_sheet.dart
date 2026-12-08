import 'package:flutter/material.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/flight_numbering.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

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

  /// "타구 2 · 0:13 · 자동"
  static String toRowLabel({
    required int flightNumber,
    required BallFlight flight,
  }) {
    final Duration markerTime = flight.markerTime ?? Duration.zero;
    return '${FlightNumbering.toName(flightNumber)}'
        ' · ${PlaybackTimeFormatter.formatWholeSeconds(markerTime)}'
        ' · ${flight.impactTime != null ? autoLabel : manualLabel}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text(title, style: BsTypography.sectionTitle),
        const SizedBox(height: BsSpacing.lg),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              children: <Widget>[
                for (final (int flightIndex, BallFlight flight)
                    in flights.indexed)
                  if (FlightNumbering.numberOf(flights, flightIndex)
                      case final int flightNumber)
                    Padding(
                      padding: const EdgeInsets.only(bottom: BsSpacing.sm),
                      child: BsPillButton(
                        label: toRowLabel(
                          flightNumber: flightNumber,
                          flight: flight,
                        ),
                        isExpanded: true,
                        isPrimary: flightIndex == selectedFlightIndex,
                        onPressed: () => Navigator.of(context).pop(flightIndex),
                      ),
                    ),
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
}
