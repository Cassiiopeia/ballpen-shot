import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/presentation/design/components/bs_app_icon.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pro_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 무료·PRO 비교표: FeatureAccess.comparisonRows 중 큰 그림이 다루지 않는 줄
class ProComparisonTable extends StatelessWidget {
  const ProComparisonTable({super.key});

  static const Map<int, TableColumnWidth> _columnWidths =
      <int, TableColumnWidth>{
        0: FlexColumnWidth(),
        1: FixedColumnWidth(BsSizes.proColumnWidth),
        2: FixedColumnWidth(BsSizes.proColumnWidth),
      };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final List<ProComparisonRow> rows = <ProComparisonRow>[
      for (final ProComparisonRow row in FeatureAccess.comparisonRows)
        // 슬로모션을 못 쓰는 기기(Android)에서는 약속하지 않음
        if (row.showcase == null &&
            (row.feature != ProFeature.slowMotion ||
                FeatureAccess.isSlowMotionSupported))
          row,
    ];
    return BsPanel(
      padding: const EdgeInsets.all(BsSpacing.cardInset),
      child: Table(
        columnWidths: _columnWidths,
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: const TableBorder(
          horizontalInside: BorderSide(color: BsColors.separatorLine),
        ),
        children: <TableRow>[
          TableRow(
            children: <Widget>[
              const SizedBox.shrink(),
              _buildHeader(
                Text(
                  texts.proFreeHeader,
                  style: BsTypography.caption.copyWith(
                    color: BsColors.textMeta,
                  ),
                ),
              ),
              _buildProCell(
                _buildHeader(
                  const BsProMark(height: BsSizes.proMarkSmallHeight),
                ),
                corners: const BorderRadius.vertical(
                  top: Radius.circular(BsRadius.sm),
                ),
              ),
            ],
          ),
          for (final (int index, ProComparisonRow row) in rows.indexed)
            TableRow(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: BsSpacing.md),
                  child: BsWordText(
                    _toFeatureLabel(texts, row.feature),
                    style: BsTypography.label,
                  ),
                ),
                _buildValue(texts, row.free, BsColors.textMeta),
                _buildProCell(
                  _buildValue(texts, row.pro, BsColors.textPrimary),
                  corners: index == rows.length - 1
                      ? const BorderRadius.vertical(
                          bottom: Radius.circular(BsRadius.sm),
                        )
                      : BorderRadius.zero,
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// 머리 칸: 앱 아이콘 + 등급 이름
  Widget _buildHeader(Widget name) => Padding(
    padding: const EdgeInsets.symmetric(vertical: BsSpacing.sm),
    child: Column(
      children: <Widget>[
        const BsAppIcon(size: BsSizes.proAppIcon),
        const SizedBox(height: BsSpacing.xs),
        name,
      ],
    ),
  );

  Widget _buildProCell(Widget child, {required BorderRadius corners}) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: BsColors.raised,
          borderRadius: corners,
        ),
        child: child,
      );

  /// 항목 코드 > 이름
  String _toFeatureLabel(AppLocalizations texts, ProFeature feature) =>
      switch (feature) {
        ProFeature.saveAndShare => texts.proRowSaveShare,
        ProFeature.newAnalysis => texts.proRowNewAnalysis,
        ProFeature.refind => texts.proRowRefind,
        ProFeature.lineStyle => texts.proRowLineStyle,
        ProFeature.lineDetail => texts.proRowLineDetail,
        ProFeature.effects => texts.proRowEffects,
        ProFeature.slowMotion => texts.proRowSlowMotion,
        ProFeature.slowSave => texts.proRowSlowSave,
        ProFeature.trajectoryDisplay => texts.proRowTrajectoryDisplay,
        ProFeature.scorecard => texts.proRowScorecard,
        ProFeature.joinShots => texts.proRowJoin,
        ProFeature.ads => texts.proRowAds,
      };

  /// 값 코드 > 글 ('됨'은 그림으로 따로 그림)
  String _toValueLabel(
    AppLocalizations texts,
    ProValue value,
  ) => switch (value) {
    ProValue.included => texts.proIncluded,
    ProValue.perDay => texts.proValuePerDay(
      FeatureAccess.freeDailyAnalysisCount,
    ),
    ProValue.refindCount => texts.proValueRefind(FeatureAccess.freeRefindCount),
    ProValue.unlimited => texts.proValueUnlimited,
    ProValue.tourOnly => texts.proValueTourOnly,
    ProValue.styleCount => texts.proValueStyleCount(trajectoryPresets.length),
    ProValue.basic => texts.proValueBasic,
    ProValue.all => texts.proValueAll,
    ProValue.adsShown => texts.proValueAdsShown,
    ProValue.adsNone => texts.proValueAdsNone,
  };

  /// 값 칸: '됨'은 체크, 없으면 가로줄
  Widget _buildValue(AppLocalizations texts, ProValue? value, Color color) {
    final Widget content = switch (value) {
      ProValue.included => Icon(
        Icons.check_rounded,
        size: BsSizes.iconSmall,
        color: color,
        semanticLabel: texts.proIncluded,
      ),
      null => Icon(
        Icons.remove_rounded,
        size: BsSizes.iconSmall,
        color: BsColors.textDisabled,
        semanticLabel: texts.proNone,
      ),
      final ProValue shown => Text(
        _toValueLabel(texts, shown),
        textAlign: TextAlign.center,
        style: BsTypography.label.copyWith(color: color),
      ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: BsSpacing.md),
      child: Center(child: content),
    );
  }
}
