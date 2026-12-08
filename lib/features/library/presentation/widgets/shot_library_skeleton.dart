import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_grid.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_header.dart';
import 'package:ballpen_shot/presentation/design/components/bs_skeleton.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 보관함 읽는 중 뼈대: 제목 > 거르기 칩 자리 > 날짜 자리 > 3열 칸 자리 (읽은 뒤 화면과 같은 배치)
class ShotLibrarySkeleton extends StatelessWidget {
  const ShotLibrarySkeleton({super.key});

  static const String loadingLabel = '보관함 읽는 중';
  static const int _placeholderTileCount = 9;
  static const double _filterChipWidth = 64;
  static const double _dateLabelWidth = 120;
  static const double _dateLabelHeight = 16;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: loadingLabel,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.only(
                left: BsSpacing.screenEdge,
                right: BsSpacing.screenEdge,
                top: BsSpacing.sm,
              ),
              child: SizedBox(
                height: BsSizes.circleButton,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    ShotLibraryHeader.title,
                    style: BsTypography.largeTitle,
                  ),
                ),
              ),
            ),
            Expanded(child: BsSkeletonPulse(child: _buildPlaceholders())),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholders() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.all(BsSpacing.screenEdge),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  BsSkeletonBlock(
                    width: _filterChipWidth,
                    height: BsSizes.chipHeight,
                    radius: BsRadius.pill,
                  ),
                  SizedBox(width: BsSpacing.sm),
                  BsSkeletonBlock(
                    width: _filterChipWidth,
                    height: BsSizes.chipHeight,
                    radius: BsRadius.pill,
                  ),
                ],
              ),
              SizedBox(height: BsSpacing.xl),
              BsSkeletonBlock(width: _dateLabelWidth, height: _dateLabelHeight),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: ShotLibraryGrid.tileGridDelegate,
            itemCount: _placeholderTileCount,
            itemBuilder: (BuildContext context, int tileIndex) =>
                const BsSkeletonBlock(radius: 0),
          ),
        ),
      ],
    );
  }
}
