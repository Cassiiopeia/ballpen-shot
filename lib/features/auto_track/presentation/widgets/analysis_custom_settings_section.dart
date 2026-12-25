import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tile_badge.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 직접 설정 3항목: 공 찾는 방법, 찾는 범위, 디봇·연습 스윙 거르기 (각 이름 + 결과 바뀜 + 선택지 2개 + 한 줄 설명)
/// 규칙이면 범위·거르기 대신 안내 한 줄, 프리셋에 없는 조합이면 정확도 안내 한 줄
class AnalysisCustomSettingsSection extends StatelessWidget {
  const AnalysisCustomSettingsSection({
    super.key,
    required this.settings,
    required this.onChanged,
  });

  final AnalysisMethodSettings settings;
  final ValueChanged<AnalysisMethodSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: BsSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _CustomSettingItem<BallSearchMethod>(
            title: texts.analysisSearchMethod,
            description: AnalysisMethodLabels.toSearchMethodDescription(
              texts,
              settings.searchMethod,
            ),
            choices: BallSearchMethod.values,
            toLabel: (BallSearchMethod method) =>
                AnalysisMethodLabels.toSearchMethodLabel(texts, method),
            selectedValue: settings.searchMethod,
            onChanged: (BallSearchMethod method) =>
                onChanged(settings.copyWith(searchMethod: method)),
          ),
          if (settings.isBallModelUsed) ...<Widget>[
            _CustomSettingItem<BallSearchRange>(
              title: texts.analysisSearchRange,
              description: AnalysisMethodLabels.toSearchRangeDescription(
                texts,
                settings.searchRange,
              ),
              choices: BallSearchRange.values,
              toLabel: (BallSearchRange range) =>
                  AnalysisMethodLabels.toSearchRangeLabel(texts, range),
              selectedValue: settings.searchRange,
              onChanged: (BallSearchRange range) =>
                  onChanged(settings.copyWith(searchRange: range)),
            ),
            _CustomSettingItem<RestBallCheckLength>(
              title: texts.analysisRestBallCheck,
              description: texts.analysisRestBallCheckDescription,
              choices: RestBallCheckLength.values,
              toLabel: (RestBallCheckLength length) =>
                  AnalysisMethodLabels.toRestBallCheckLabel(texts, length),
              selectedValue: settings.restBallCheckLength,
              onChanged: (RestBallCheckLength length) =>
                  onChanged(settings.copyWith(restBallCheckLength: length)),
            ),
          ],
        ],
      ),
    );
  }
}

/// 항목 하나: 이름 + 결과 바뀜 딱지 > 선택지 2개 > 한 줄 설명
class _CustomSettingItem<T> extends StatelessWidget {
  const _CustomSettingItem({
    required this.title,
    required this.description,
    required this.choices,
    required this.toLabel,
    required this.selectedValue,
    required this.onChanged,
  });

  final String title;
  final String description;
  final List<T> choices;
  final String Function(T choice) toLabel;
  final T selectedValue;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: BsSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              // 큰 글자·긴 이름은 줄바꿈
              Flexible(child: Text(title, style: BsTypography.label)),
              const SizedBox(width: BsSpacing.sm),
              BsTileBadge(
                label: AppLocalizations.of(context).analysisResultChanges,
              ),
            ],
          ),
          const SizedBox(height: BsSpacing.sm),
          BsSegmentedControl<T>(
            options: <BsSegmentOption<T>>[
              for (final T choice in choices)
                BsSegmentOption<T>(label: toLabel(choice), value: choice),
            ],
            selectedValue: selectedValue,
            onChanged: onChanged,
          ),
          const SizedBox(height: BsSpacing.xs),
          Text(
            description,
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
