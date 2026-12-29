import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import 'bs_film_strip_painter.dart';
import 'bs_film_zoom.dart';

/// 필름 본체: 둥근 모서리 창 안에 viewport 자리로 놓은 썸네일 칸 + 구간·눈금 그림
class BsFilmReel extends StatelessWidget {
  const BsFilmReel({
    super.key,
    required this.viewport,
    required this.height,
    required this.cellCount,
    required this.thumbnails,
    required this.painter,
    this.cellEdges,
  });

  final BsFilmViewport viewport;
  final double height;
  final int cellCount;
  // 칸 순서대로 (모자라면 빈 칸)
  final List<Uint8List> thumbnails;
  final BsFilmStripPainter painter;
  // 칸 경계 (0..1, cellCount + 1개), null: 같은 폭 (느리게 하는 구간의 칸이 넓어짐)
  final List<double>? cellEdges;

  @override
  Widget build(BuildContext context) {
    final int shownCellCount = math.max(1, cellCount);
    final double cellWidth = viewport.width / shownCellCount;
    final List<double>? edges = cellEdges;
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.sm / 2),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: <Widget>[
          Positioned(
            left: viewport.left,
            top: 0,
            width: viewport.width,
            height: height,
            child: RepaintBoundary(
              child: Stack(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      for (
                        int cellIndex = 0;
                        cellIndex < shownCellCount;
                        cellIndex++
                      )
                        _buildCell(
                          cellIndex,
                          edges == null || edges.length != shownCellCount + 1
                              ? cellWidth
                              : (edges[cellIndex + 1] - edges[cellIndex]) *
                                    viewport.width,
                        ),
                    ],
                  ),
                  Positioned.fill(child: CustomPaint(painter: painter)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 칸 하나: 썸네일(읽기 전에는 빈 칸) + 오른쪽 경계선
  Widget _buildCell(int cellIndex, double cellWidth) {
    final Uint8List? thumbnail = cellIndex < thumbnails.length
        ? thumbnails[cellIndex]
        : null;
    return Container(
      width: cellWidth,
      height: height,
      decoration: const BoxDecoration(
        color: BsColors.filmCellPlaceholder,
        border: Border(
          right: BorderSide(
            color: BsColors.filmCellDivider,
            width: BsSizes.borderWidth,
          ),
        ),
      ),
      child: thumbnail == null
          ? null
          : Image.memory(
              thumbnail,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            ),
    );
  }
}
