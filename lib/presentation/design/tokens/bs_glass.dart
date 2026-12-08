import 'dart:ui';

import 'bs_colors.dart';
import 'bs_radius.dart';

/// 유리 면 토큰 (#309): 뒤 화면 흐림 > 채도 올림·어둡게, 위 가장자리 반사광, 불투명 대체 바탕
/// 밝기 배율 근거: 흰 영상 위 결과 #222222 > 보조 글자(textSecondary) 대비 4.6, 주 글자 14.6
abstract final class BsGlass {
  // 뒤 화면 흐림 세기 (논리 픽셀 sigma)
  static const double blurSigma = 24;
  // 채도 배율 (1: 그대로, 흐린 잔디·하늘 색이 회색으로 죽지 않게)
  static const double saturation = 1.5;
  // 밝기 배율: 흰색 1.0 > 0.135
  static const double brightness = 0.135;
  // 위쪽 두 모서리 반경
  static const double topCornerRadius = BsRadius.inner;
  static const Color edgeHighlight = BsColors.glassEdgeHighlight;
  // 고대비 설정·흐림 끈 기기의 불투명 바탕
  static const Color opaqueFill = BsColors.surface;

  // Rec.709 밝기 가중치 (채도 행렬용)
  static const double _redLuma = 0.2126;
  static const double _greenLuma = 0.7152;
  static const double _blueLuma = 0.0722;

  /// 흐린 뒤 화면 색 보정: 채도 saturation배 > 밝기 brightness배 (회색은 밝기만 바뀜)
  static final ColorFilter backdropColorFilter = ColorFilter.matrix(
    _toSaturationBrightnessMatrix(),
  );

  static List<double> _toSaturationBrightnessMatrix() {
    const double grayShare = 1 - saturation;
    List<double> toRow(int channelIndex) => <double>[
      brightness *
          (_redLuma * grayShare + (channelIndex == 0 ? saturation : 0)),
      brightness *
          (_greenLuma * grayShare + (channelIndex == 1 ? saturation : 0)),
      brightness *
          (_blueLuma * grayShare + (channelIndex == 2 ? saturation : 0)),
      0,
      0,
    ];
    return <double>[
      ...toRow(0),
      ...toRow(1),
      ...toRow(2),
      // 알파 그대로
      0, 0, 0, 1, 0,
    ];
  }
}
