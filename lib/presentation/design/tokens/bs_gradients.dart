import 'package:flutter/widgets.dart';

import 'bs_colors.dart';

/// 그라데이션 토큰: 편집 영상 아래 가장자리 그늘 (판 없이 영상에 녹아듦)
abstract final class BsGradients {
  // 아래 가장자리: 검정 85% 유지 > 위 끝 흐림 구간에서 투명 (펼친 눈금자·프레임 글자도 진한 구간 안)
  static LinearGradient videoBottomEdge({required double fadeFraction}) {
    return LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: const <Color>[
        BsColors.videoBottomEdgeShade,
        BsColors.videoBottomEdgeShade,
        BsColors.transparent,
      ],
      stops: <double>[0, 1 - fadeFraction, 1],
    );
  }
}
