import 'package:flutter/widgets.dart';

import 'bs_colors.dart';

/// 그라데이션 토큰: 편집 영상 위아래 가장자리 그늘, 옵션 시트 바탕 (판 없이 영상에 녹아듦)
abstract final class BsGradients {
  // 위 가장자리 검정 60% > 아래로 투명
  static const LinearGradient videoTopEdge = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[BsColors.videoTopEdgeShade, BsColors.transparent],
  );

  // 아래 가장자리 검정 70% > 위로 투명
  static const LinearGradient videoBottomEdge = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: <Color>[BsColors.videoBottomEdgeShade, BsColors.transparent],
  );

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
