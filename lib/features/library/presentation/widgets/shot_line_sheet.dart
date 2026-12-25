import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/application/shot_line_change_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_line_change.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_line_options.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_line_preview.dart';
import 'package:ballpen_shot/features/pro/presentation/locked_style_preview.dart';
import 'package:ballpen_shot/features/trajectory/presentation/locked_style_preview_provider.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 고른 샷의 선 바꾸기 시트: 위 샷 그림(바로 바뀜) > 모양·색·두께·꼬리 > "샷 N개 바꾸기"
/// 적용하면 true 를 돌려주며 닫힘
class ShotLineSheet extends ConsumerStatefulWidget {
  const ShotLineSheet({
    super.key,
    required this.shots,
    required this.resolveFilePath,
    this.initialChange = const ShotLineChange(),
  });

  // 시트 높이: 화면 대비 (위 그림과 아래 고르기가 함께 보이는 크기)
  static const double _heightFraction = 0.9;

  final List<Shot> shots;
  final String? Function(String? relativePath) resolveFilePath;

  /// 설정 "기존 샷에도 적용"에서 온 선 (시트를 열면 이미 골라져 있음)
  final ShotLineChange initialChange;

  static Future<bool?> show(
    BuildContext context, {
    required List<Shot> shots,
    required String? Function(String? relativePath) resolveFilePath,
    ShotLineChange initialChange = const ShotLineChange(),
  }) => showBsBottomSheet<bool>(
    context: context,
    builder: (BuildContext context) => ShotLineSheet(
      shots: shots,
      resolveFilePath: resolveFilePath,
      initialChange: initialChange,
    ),
  );

  @override
  ConsumerState<ShotLineSheet> createState() => _ShotLineSheetState();
}

class _ShotLineSheetState extends ConsumerState<ShotLineSheet> {
  late ShotLineChange _change = widget.initialChange;
  // 바꾼 선을 입힌 샷: 고를 때만 다시 만듦 (빌드마다 만들면 그림이 다시 전환됨)
  late List<Shot> _previewShots = _applyToShots(_change);
  // 저장 중에는 다시 누르지 못함
  bool _isApplying = false;

  List<Shot> _applyToShots(ShotLineChange change) => <Shot>[
    for (final Shot shot in widget.shots)
      shot.copyWith(
        content: change.applyTo(shot.content, BsColors.trajectoryPalette),
      ),
  ];

  void _onPicked(ShotLineChange change) => setState(() {
    _change = change;
    _previewShots = _applyToShots(change);
  });

  /// 잠긴 값: 첫 샷 선에 입혀 잠깐 미리 보기 > PRO 안내 (사면 고름)
  void _onLockedPicked(ShotLineChange change) => unawaited(
    showLockedStylePreview(
      context,
      ref,
      preview: change.applyToStyle(
        widget.shots.first.content.style,
        BsColors.trajectoryPalette,
      ),
      onUnlocked: () => _onPicked(change),
    ),
  );

  Future<void> _onApplyPressed() async {
    setState(() => _isApplying = true);
    await ref
        .read(shotLineChangeProvider.notifier)
        .apply(
          <String>{for (final Shot shot in widget.shots) shot.id},
          _change,
          BsColors.trajectoryPalette,
        );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final bool hasAllLineStyles = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.hasAllLineStyles,
      ),
    );
    final AppLocalizations texts = AppLocalizations.of(context);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * ShotLineSheet._heightFraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          BsSheetTitle(texts.libraryLineSheetTitle),
          ShotLinePreview(
            shots: _previewShots,
            lockedStyle: ref.watch(lockedStylePreviewProvider),
            resolveFilePath: widget.resolveFilePath,
          ),
          const SizedBox(height: BsSpacing.md),
          Expanded(
            child: ShotLineOptions(
              change: _change,
              shots: _previewShots,
              hasAllLineStyles: hasAllLineStyles,
              onPicked: _onPicked,
              onLockedPicked: _onLockedPicked,
            ),
          ),
          const SizedBox(height: BsSpacing.md),
          BsPillButton(
            label: texts.libraryLineApply(widget.shots.length),
            isPrimary: true,
            isExpanded: true,
            onPressed: _change.isEmpty || _isApplying ? null : _onApplyPressed,
          ),
        ],
      ),
    );
  }
}
