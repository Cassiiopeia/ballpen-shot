import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_haptics.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_label_fit.dart';
import 'bs_pressable.dart';
import 'bs_segment_layout.dart';

/// 세그먼트 한 칸: 화면에 보이는 라벨(아이콘이 있으면 아이콘, 라벨은 음성 안내) + 고르면 반환되는 값
class BsSegmentOption<T> {
  const BsSegmentOption({required this.label, required this.value, this.icon});

  final String label;
  final IconData? icon;
  final T value;
}

/// 옵션 선택 한 줄: 고를 수 있는 값을 모두 보여 주고 누르면 바로 선택
/// 바탕은 판 색 + 1px 선, 선택 칸은 흰 채움 + 검은 글자, 칸 높이가 누름 영역이고 보이는 바탕과 고른 바탕은 안쪽으로 들임
/// 글자 크기는 한 줄이 같음: 균등 폭 > 하한(12)에 걸리면 글자 길이에 비례한 폭
/// 큰 글자에서는 글자를 줄이지 않고 선택 줄을 나눔 (묶음마다 글자 크기가 같음)
class BsSegmentedControl<T> extends StatelessWidget {
  const BsSegmentedControl({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onChanged,
    this.isCompact = false,
  });

  // 분석 탭은 보이는 판만 칩 높이로 줄이고 누름 영역은 그대로 유지
  final bool isCompact;
  final List<BsSegmentOption<T>> options;
  final T selectedValue;
  final ValueChanged<T> onChanged;

  // 글자를 이 비율 아래로 줄여야 하면 좁은 자리로 봄
  static const double _crampedLabelScale = 0.85;

  // 이 비율 이상이면 줄이지 않은 것으로 봄 (글자 폭 반올림 오차)
  static const double _unshrunkLabelScale = 0.999;

  /// 주어진 폭에 선택지를 넣으면 글자가 눈에 띄게 작아지는지 (한 줄 전체 폭을 쓸지 판단)
  static bool isCramped(
    BuildContext context,
    List<String> labels,
    double width,
  ) {
    final BsSegmentLayout layout = BsSegmentLayout.resolve(
      rowWidth: width - BsSpacing.xs * 2,
      cellPadding: BsSpacing.xs,
      contentWidths: <double>[
        for (final String label in labels)
          BsLabelFit.measureWidth(context, label, BsTypography.label),
      ],
      isIconCells: List<bool>.filled(labels.length, false),
      minimumLabelScale: _crampedLabelScale,
    );
    return layout.labelScale < _crampedLabelScale;
  }

  @override
  Widget build(BuildContext context) {
    if (!BsTypography.isLargeText(context)) return _buildTrack(options);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final List<BsSegmentOption<T>> rowOptions in _splitIntoRows(
            context,
            constraints.maxWidth - _trackPadding * 2,
          ))
            _buildTrack(rowOptions),
        ],
      ),
    );
  }

  /// 글자를 줄이지 않고 들어가는 가장 적은 줄 수로 나눔 (한 칸씩도 넘치면 그 칸만 줄임)
  List<List<BsSegmentOption<T>>> _splitIntoRows(
    BuildContext context,
    double rowWidth,
  ) {
    List<List<BsSegmentOption<T>>> rows = <List<BsSegmentOption<T>>>[options];
    for (int rowCount = 1; rowCount <= options.length; rowCount++) {
      final int cellsPerRow = (options.length / rowCount).ceil();
      rows = <List<BsSegmentOption<T>>>[
        for (int start = 0; start < options.length; start += cellsPerRow)
          options.sublist(start, math.min(start + cellsPerRow, options.length)),
      ];
      final bool isFitting = rows.every(
        (List<BsSegmentOption<T>> rowOptions) =>
            _resolveLayout(context, rowWidth, rowOptions).labelScale >=
            _unshrunkLabelScale,
      );
      if (isFitting) break;
    }
    return rows;
  }

  double get _trackPadding => isCompact ? BsSpacing.xxs : BsSpacing.xs;

  /// 선택 줄 하나: 바탕 판 > 고른 칸 바탕 > 칸
  Widget _buildTrack(List<BsSegmentOption<T>> rowOptions) {
    final double trackInset = isCompact
        ? (BsSizes.touchTarget - BsSizes.chipHeight) / 2
        : BsSizes.segmentedTrackInset;
    final int selectedIndex = rowOptions.indexWhere(
      (BsSegmentOption<T> option) => option.value == selectedValue,
    );
    return Stack(
      children: <Widget>[
        Positioned.fill(
          top: trackInset,
          bottom: trackInset,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: BsColors.card,
              border: Border.all(color: BsColors.line),
              borderRadius: BorderRadius.circular(BsRadius.pill),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: _trackPadding),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final BsSegmentLayout layout = _resolveLayout(
                context,
                constraints.maxWidth,
                rowOptions,
              );
              return Stack(
                children: <Widget>[
                  if (selectedIndex >= 0)
                    _buildIndicator(context, layout, selectedIndex, trackInset),
                  _buildRow(layout, rowOptions),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  double get _cellPadding => isCompact ? BsSpacing.xxs : BsSpacing.xs;

  TextStyle get _labelStyle =>
      isCompact ? BsTypography.meta : BsTypography.label;

  /// 글자 폭 재기 > 칸 폭과 글자 비율 결정
  BsSegmentLayout _resolveLayout(
    BuildContext context,
    double rowWidth,
    List<BsSegmentOption<T>> rowOptions,
  ) {
    final double scaledFontSize = MediaQuery.textScalerOf(
      context,
    ).scale(_labelStyle.fontSize!);
    return BsSegmentLayout.resolve(
      rowWidth: rowWidth,
      cellPadding: _cellPadding,
      contentWidths: <double>[
        for (final BsSegmentOption<T> option in rowOptions)
          option.icon != null
              ? BsSizes.iconSmall
              : BsLabelFit.measureWidth(context, option.label, _labelStyle),
      ],
      isIconCells: <bool>[
        for (final BsSegmentOption<T> option in rowOptions) option.icon != null,
      ],
      // 화면에 그려지는 글자가 가장 작은 글자 토큰 아래로 내려가지 않는 비율
      minimumLabelScale: math.min(
        1,
        BsTypography.caption.fontSize! / scaledFontSize,
      ),
    );
  }

  /// 고른 칸 바탕: 그 칸의 위치·폭으로 미끄러지며 이동
  Widget _buildIndicator(
    BuildContext context,
    BsSegmentLayout layout,
    int selectedIndex,
    double trackInset,
  ) {
    return AnimatedPositioned(
      duration: BsMotion.resolve(context, BsMotion.tabSlide),
      curve: BsMotion.curve,
      left: layout.toCellLeft(selectedIndex),
      width: layout.cellWidths[selectedIndex],
      top: trackInset + BsSpacing.xxs,
      bottom: trackInset + BsSpacing.xxs,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: BsColors.accent,
          borderRadius: BorderRadius.circular(BsRadius.pill),
        ),
      ),
    );
  }

  Widget _buildRow(
    BsSegmentLayout layout,
    List<BsSegmentOption<T>> rowOptions,
  ) {
    return Row(
      children: <Widget>[
        for (final (int index, BsSegmentOption<T> option) in rowOptions.indexed)
          Expanded(
            // 폭 비율을 정수로 (균등 배치면 모두 같은 값)
            flex: (layout.cellWidths[index] * 1000).round(),
            child: _buildSegment(option, layout.labelScale),
          ),
      ],
    );
  }

  Widget _buildSegment(BsSegmentOption<T> option, double labelScale) {
    final bool isSelected = option.value == selectedValue;
    return BsPressable(
      semanticLabel: option.label,
      isSelected: isSelected,
      haptic: BsHaptics.selection,
      onPressed: () => onChanged(option.value),
      child: Container(
        height: BsSizes.touchTarget,
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: _cellPadding),
        child: _buildSegmentContent(
          option,
          isSelected ? BsColors.onAccent : BsColors.textSecondary,
          labelScale,
        ),
      ),
    );
  }

  Widget _buildSegmentContent(
    BsSegmentOption<T> option,
    Color color,
    double labelScale,
  ) {
    final IconData? icon = option.icon;
    if (icon != null) return Icon(icon, size: BsSizes.iconSmall, color: color);
    // FittedBox: 글자 폭 반올림 오차만 흡수
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        option.label,
        maxLines: 1,
        style: BsLabelFit.scaleStyle(
          _labelStyle,
          labelScale,
        ).copyWith(color: color),
      ),
    );
  }
}
