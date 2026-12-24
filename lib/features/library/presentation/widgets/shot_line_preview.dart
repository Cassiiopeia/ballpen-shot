import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_tile_preview.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 선 바꾸기 위쪽: 고른 샷의 실제 그림 (1개는 크게, 여러 개는 4열 스크롤, 보이는 칸만 만듦)
class ShotLinePreview extends StatelessWidget {
  const ShotLinePreview({
    super.key,
    required this.shots,
    required this.resolveFilePath,
    this.lockedStyle,
  });

  // 그림 영역 높이 (화면 높이 대비, 아래 고르기 자리를 남김)
  static const double _heightFraction = 0.28;
  static const int _columnCount = 4;
  // 칸 가로 / 세로 (보관함 칸과 같음)
  static const double _tileAspectRatio = 3 / 4;

  final List<Shot> shots;
  final String? Function(String? relativePath) resolveFilePath;

  /// 잠긴 선 미리 보기 중이면 모든 칸에 이 선 (null: 고른 선)
  final TrajectoryStyle? lockedStyle;

  @override
  Widget build(BuildContext context) {
    final double height = MediaQuery.sizeOf(context).height * _heightFraction;
    return SizedBox(
      height: height,
      child: shots.length == 1
          ? Center(
              child: AspectRatio(
                aspectRatio: _tileAspectRatio,
                child: _buildTile(shots.single),
              ),
            )
          : GridView.builder(
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _columnCount,
                mainAxisSpacing: BsSpacing.xxs,
                crossAxisSpacing: BsSpacing.xxs,
                childAspectRatio: _tileAspectRatio,
              ),
              itemCount: shots.length,
              itemBuilder: (BuildContext context, int position) =>
                  _buildTile(shots[position]),
            ),
    );
  }

  Widget _buildTile(Shot shot) {
    final TrajectoryStyle? locked = lockedStyle;
    return ClipRRect(
      key: ValueKey<String>(shot.id),
      borderRadius: BorderRadius.circular(BsRadius.sm),
      child: ShotTilePreview(
        shot: locked == null
            ? shot
            : shot.copyWith(content: shot.content.copyWith(style: locked)),
        thumbnailFilePath: resolveFilePath(shot.thumbnailRelativePath),
      ),
    );
  }
}
