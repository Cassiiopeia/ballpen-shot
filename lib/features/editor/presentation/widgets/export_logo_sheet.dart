import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/export_logo.dart';
import 'package:ballpen_shot/features/editor/application/export_logo_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/export/export_logo_overlay.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 내 로고 시트 열기 (설정, 저장 옵션이 같이 씀)
Future<void> showExportLogoSheet(BuildContext context) =>
    showBsBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) => const ExportLogoSheet(),
    );

/// 영상에 놓인 모습 미리보기 + 위치 + 그림 고르기 + 넣기·빼기
class ExportLogoSheet extends ConsumerWidget {
  const ExportLogoSheet({super.key});

  static const String title = '내 로고';
  static const String pickLabel = '로고 그림 고르기';
  static const String changeLabel = '그림 바꾸기';
  static const String removeLabel = '영상에 넣지 않기';
  static const String doneLabel = '확인';
  // 미리보기 영상 비율
  static const double previewAspectRatio = 16 / 9;

  // 위치 칩 배치 (화면에 보이는 모서리 그대로)
  static const List<List<ExportLogoCorner>> cornerRows =
      <List<ExportLogoCorner>>[
        <ExportLogoCorner>[ExportLogoCorner.topLeft, ExportLogoCorner.topRight],
        <ExportLogoCorner>[
          ExportLogoCorner.bottomLeft,
          ExportLogoCorner.bottomRight,
        ],
      ];

  static const Map<ExportLogoCorner, String> cornerLabels =
      <ExportLogoCorner, String>{
        ExportLogoCorner.topLeft: '왼쪽 위',
        ExportLogoCorner.topRight: '오른쪽 위',
        ExportLogoCorner.bottomLeft: '왼쪽 아래',
        ExportLogoCorner.bottomRight: '오른쪽 아래',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ExportLogo logo = ref.watch(exportLogoProvider);
    final ExportLogoNotifier notifier = ref.read(exportLogoProvider.notifier);
    final String? imagePath = logo.imagePath;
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
                _buildPreview(logo),
                if (imagePath != null) ...<Widget>[
                  const SizedBox(height: BsSpacing.lg),
                  // 영상 모서리와 같은 모양 (위 줄, 아래 줄)
                  for (final List<ExportLogoCorner> row
                      in cornerRows) ...<Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        for (final ExportLogoCorner corner in row)
                          Padding(
                            padding: const EdgeInsets.all(BsSpacing.xs),
                            child: BsFilterChip(
                              label: cornerLabels[corner]!,
                              isSelected: logo.corner == corner,
                              onPressed: () =>
                                  unawaited(notifier.selectCorner(corner)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: BsSpacing.xl),
        if (imagePath == null)
          BsPillButton(
            label: pickLabel,
            isExpanded: true,
            isPrimary: true,
            onPressed: () => unawaited(notifier.pickImage()),
          )
        else ...<Widget>[
          BsPillButton(
            label: doneLabel,
            isExpanded: true,
            isPrimary: true,
            onPressed: () {
              unawaited(notifier.setOn(isOn: true));
              Navigator.of(context).pop();
            },
          ),
          const SizedBox(height: BsSpacing.sm),
          BsPillButton(
            label: changeLabel,
            isExpanded: true,
            onPressed: () => unawaited(notifier.pickImage()),
          ),
          if (logo.isOn) ...<Widget>[
            const SizedBox(height: BsSpacing.sm),
            BsPillButton(
              label: removeLabel,
              isExpanded: true,
              isTextOnly: true,
              onPressed: () {
                unawaited(notifier.setOn(isOn: false));
                Navigator.of(context).pop();
              },
            ),
          ],
        ],
      ],
    );
  }

  /// 코스 장면 위에 실제 저장과 같은 비율·위치로 로고 표시
  Widget _buildPreview(ExportLogo logo) {
    final String? imagePath = logo.imagePath;
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.inner),
      child: AspectRatio(
        aspectRatio: previewAspectRatio,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final Size frame = constraints.biggest;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                const BsIllustration.fill(
                  kind: BsIllustrationKind.trajectoryPreviewScene,
                ),
                if (imagePath != null) _placedImage(frame, imagePath, logo),
              ],
            );
          },
        ),
      ),
    );
  }

  /// 저장과 같은 최대 크기 상자 안에서 모서리에 붙임
  Widget _placedImage(Size frame, String imagePath, ExportLogo logo) {
    final double margin =
        frame.shortestSide * ExportLogoOverlayWriter.marginFraction;
    final Alignment alignment = switch (logo.corner) {
      ExportLogoCorner.topLeft => Alignment.topLeft,
      ExportLogoCorner.topRight => Alignment.topRight,
      ExportLogoCorner.bottomLeft => Alignment.bottomLeft,
      ExportLogoCorner.bottomRight => Alignment.bottomRight,
    };
    return Padding(
      padding: EdgeInsets.all(margin),
      child: Align(
        alignment: alignment,
        child: SizedBox(
          width: frame.width * ExportLogoOverlayWriter.maximumWidthFraction,
          height: frame.height * ExportLogoOverlayWriter.maximumHeightFraction,
          child: Image.file(
            File(imagePath),
            fit: BoxFit.contain,
            alignment: alignment,
          ),
        ),
      ),
    );
  }
}
