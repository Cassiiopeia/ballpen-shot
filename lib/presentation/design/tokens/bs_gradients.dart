import 'package:flutter/widgets.dart';

import 'bs_colors.dart';

/// 그라데이션 토큰: 편집 영상 위아래 가장자리 그늘, 옵션 시트 바탕 (판 없이 영상에 녹아듦)
abstract final class BsGradients {
  // 위 가장자리: 검정 80% 유지 > 아래 끝 흐림 구간에서 투명 (멈춤 위치는 그늘 높이 대비)
  static LinearGradient videoTopEdge({required double fadeFraction}) {
    return _videoEdge(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      shade: BsColors.videoTopEdgeShade,
      fadeFraction: fadeFraction,
    );
  }

  // 아래 가장자리: 검정 85% 유지 > 위 끝 흐림 구간에서 투명 (펼친 눈금자·프레임 글자도 진한 구간 안)
  static LinearGradient videoBottomEdge({required double fadeFraction}) {
    return _videoEdge(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      shade: BsColors.videoBottomEdgeShade,
      fadeFraction: fadeFraction,
    );
  }

  static LinearGradient _videoEdge({
    required Alignment begin,
    required Alignment end,
    required Color shade,
    required double fadeFraction,
  }) {
    return LinearGradient(
      begin: begin,
      end: end,
      colors: <Color>[shade, shade, BsColors.transparent],
      stops: <double>[0, 1 - fadeFraction, 1],
    );
  }

  // 옵션 시트: 위 경계 투명 > 흐림 구간 지나 검정 82% (멈춤 위치는 시트 높이 대비)
  static LinearGradient optionSheet({required double fadeFraction}) {
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: const <Color>[
        BsColors.transparent,
        BsColors.optionSheetShade,
        BsColors.optionSheetShade,
      ],
      stops: <double>[0, fadeFraction, 1],
    );
  }
}
